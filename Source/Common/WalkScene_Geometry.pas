unit WalkScene_Geometry;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 固定消失点への投影、視点手前のクリッピング、距離による霞と配置用ハッシュ。

interface

uses AviUtl2FilterTypes, WalkScene_Raster;

const
  WALK_NEAR = 0.55;
  WALK_CELL = 5.0;
  WALK_REPEAT_CELLS = 262144;

type
  TWorldPoint = record
    X, Y, Z: Double;
  end;

  TWalkView = record
    // 1 露光の間だけ描画器から借りる。Z と Advance はワールド距離、Focal は画素単位。
    Raster: TWalkRaster;
    CenterX, Horizon, Focal, EyeX, EyeY, RoadHalf, SidewalkWidth, Distance, Advance: Double;
    Seed: Integer;
    FogColor: TPIXEL_RGBA;
    // 横位置は描画倍率に比例して反映し、奥の収束点を固定する。
    function ScreenX(X, Scale: Double): Double; inline;
    // 奥行き Z と局所の不透明度を適用して、その距離の前景色を得る。
    function DistantInk(const Ink: TPIXEL_RGBA; Z: Double; Opacity: Double = 1): TPIXEL_RGBA;
    // 3～8 頂点の凸面を近接面で切り、出力ラスタへ RGBA 合成する。
    procedure Face(const Corners: array of TWorldPoint; const Ink: TPIXEL_RGBA);
    // ワールド座標の矩形を現在のラスタへ描く。Y は地面からの高さ。
    procedure Ground(X0, X1, Z0, Z1: Double; const Ink: TPIXEL_RGBA; Y: Double = 0);
    procedure Front(X0, X1, Y0, Y1, Z: Double; const Ink: TPIXEL_RGBA);
    procedure Side(X, Y0, Y1, Z0, Z1: Double; const Ink: TPIXEL_RGBA);
  end;

  // 横方向の周期配置。X はカメラ移動後のワールド座標。
  TWalkStrip = record
    First, Last: Integer;
    Step, Phase: Double;
    function X(Index: Integer): Double; inline;
  end;

// 指定奥行きの等間隔配置について、はみ出す形状を含む可視区間を返す。
function VisibleStrip(const View: TWalkView; Travel, Z, Step: Double): TWalkStrip;
function World(X, Y, Z: Double): TWorldPoint;
function Smooth01(Value: Double): Double;
// 正の周期に対し、負の座標も 0 以上・周期未満の位置へ戻す。
function WrapPosition(Position, Period: Double): Double;
// 行番号の循環は長い距離の繰り返しと負の移動を同じ配置へ対応させる。
function SceneNoise(Seed, Row, Channel: Integer): Double;

implementation

uses System.Math;

function TWalkStrip.X(Index: Integer): Double;
begin
  Result := Index * Step - Phase;
end;

function VisibleStrip(const View: TWalkView; Travel, Z, Step: Double): TWalkStrip;
var
  HalfWidth, Center: Double;
begin
  Result.Step := Step;
  Result.Phase := WrapPosition(Travel, Step * WALK_REPEAT_CELLS);
  if Step * View.Focal / Z < 0.64 then
  begin
    Result.First := 1;
    Result.Last := 0;
    Exit;
  end;
  HalfWidth := View.CenterX / View.Focal * Z;
  Center := View.EyeX + Result.Phase;
  Result.First := Floor((Center - HalfWidth) / Step) - 2;
  Result.Last := Ceil((Center + HalfWidth) / Step) + 2;
end;

function World(X, Y, Z: Double): TWorldPoint;
begin
  Result.X := X;
  Result.Y := Y;
  Result.Z := Z;
end;

function Smooth01(Value: Double): Double;
begin
  Value := EnsureRange(Value, 0.0, 1.0);
  Result := Value * Value * (3 - 2 * Value);
end;

function WrapPosition(Position, Period: Double): Double;
begin
  Result := Frac(Position / Period);
  if Result < 0 then Result := Result + 1;
  Result := Result * Period;
end;

function SceneNoise(Seed, Row, Channel: Integer): Double;
var
  Bits: Cardinal;
begin
  Bits := Cardinal(Row and (WALK_REPEAT_CELLS - 1)) xor
    Cardinal((UInt64(Seed) * $9E3779B9 + UInt64(Channel) * $85EBCA77) and $FFFFFFFF);
  Bits := Cardinal((UInt64(Bits xor (Bits shr 16)) * $7FEB352D) and $FFFFFFFF);
  Bits := Cardinal((UInt64(Bits xor (Bits shr 15)) * $846CA68B) and $FFFFFFFF);
  Result := (Bits xor (Bits shr 16)) * (1.0 / 4294967296.0);
end;

function TWalkView.ScreenX(X, Scale: Double): Double;
begin
  Result := CenterX + (X - EyeX) * Scale;
end;

function TWalkView.DistantInk(const Ink: TPIXEL_RGBA; Z, Opacity: Double): TPIXEL_RGBA;
var
  Fade: Double;
begin
  Fade := Smooth01((Z / Distance - 0.27) / 0.73);
  Result := Tint(Ink, FogColor, Fade * 0.82);
  Result.A := Round(Ink.A * Opacity * (1 - Fade));
end;

procedure TWalkView.Face(const Corners: array of TWorldPoint; const Ink: TPIXEL_RGBA);
var
  Points: array[0..15] of TWalkPoint;
  Previous, Current: TWorldPoint;
  I, Count: Integer;
  T: Double;

  procedure Project(X, Y, Z: Double);
  var
    Scale: Double;
  begin
    Scale := Focal / Z;
    Points[Count] := Point2(ScreenX(X, Scale), Horizon + (EyeY - Y) * Scale);
    Inc(Count);
  end;

begin
  if (Ink.A = 0) or (Length(Corners) < 3) then Exit;
  Count := 0;
  Previous := Corners[High(Corners)];
  for I := 0 to High(Corners) do
  begin
    Current := Corners[I];
    if (Previous.Z < WALK_NEAR) <> (Current.Z < WALK_NEAR) then
    begin
      T := (WALK_NEAR - Previous.Z) / (Current.Z - Previous.Z);
      Project(Previous.X + (Current.X - Previous.X) * T,
        Previous.Y + (Current.Y - Previous.Y) * T, WALK_NEAR);
    end;
    if Current.Z >= WALK_NEAR then
      Project(Current.X, Current.Y, Current.Z);
    Previous := Current;
  end;
  if Count >= 3 then
    Raster.Polygon(Slice(Points, Count), Ink);
end;

procedure TWalkView.Ground(X0, X1, Z0, Z1: Double; const Ink: TPIXEL_RGBA; Y: Double);
begin
  Face([World(X0, Y, Z0), World(X1, Y, Z0), World(X1, Y, Z1), World(X0, Y, Z1)], Ink);
end;

procedure TWalkView.Front(X0, X1, Y0, Y1, Z: Double; const Ink: TPIXEL_RGBA);
begin
  Face([World(X0, Y0, Z), World(X1, Y0, Z), World(X1, Y1, Z), World(X0, Y1, Z)], Ink);
end;

procedure TWalkView.Side(X, Y0, Y1, Z0, Z1: Double; const Ink: TPIXEL_RGBA);
begin
  Face([World(X, Y0, Z0), World(X, Y0, Z1), World(X, Y1, Z1), World(X, Y1, Z0)], Ink);
end;

end.
