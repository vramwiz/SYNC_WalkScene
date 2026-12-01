unit WalkScene_Raster;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// スキャンラインによる RGBA 図形描画と、移動中の時間サンプルの合成。

interface

uses AviUtl2FilterTypes;

type
  TWalkPoint = record
    X, Y: Double;
  end;

  TWalkRaster = class
  private
    FWidth, FHeight: Integer;
    FPixels: array of TPIXEL_RGBA;
    procedure Blend(Pixel: PPIXEL_RGBA; const Ink: TPIXEL_RGBA; Alpha: Integer);
  public
    // 自身が所有する画素配列を再利用し、透明なフレームを作る。
    procedure Clear(Width, Height: Integer);
    // 画素行の半開区間 [Left, Right) をクリップし、端の画素だけ面積で補間する。
    procedure Span(Y: Integer; Left, Right: Double; const Ink: TPIXEL_RGBA);
    // 画素座標の凸多角形を非乗算 RGBA で現在のフレームへ合成する。
    procedure Polygon(const Vertices: array of TWalkPoint; const Ink: TPIXEL_RGBA);
    // 同寸法の前後フレームを借り、アルファ乗算値で加重平均して自身だけを書き換える。
    procedure AverageExposure(const Before, After: TWalkRaster);
    // アドレスは次回の Clear またはインスタンスの解放まで有効。
    function Data: PPIXEL_RGBA;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
  end;

// $RRGGBB を不透明な画素色へ変換する。色補間・明度調整では元のアルファを維持する。
function Color(RGB: Cardinal): TPIXEL_RGBA;
function Tint(const Base, Target: TPIXEL_RGBA; Amount: Double): TPIXEL_RGBA;
function Shade(const Base: TPIXEL_RGBA; Brightness: Double): TPIXEL_RGBA;
function Point2(X, Y: Double): TWalkPoint;

implementation

uses System.Math;

function Color(RGB: Cardinal): TPIXEL_RGBA;
begin
  Result.R := (RGB shr 16) and 255;
  Result.G := (RGB shr 8) and 255;
  Result.B := RGB and 255;
  Result.A := 255;
end;

function Tint(const Base, Target: TPIXEL_RGBA; Amount: Double): TPIXEL_RGBA;
begin
  Result.R := Round(Base.R + (Target.R - Base.R) * Amount);
  Result.G := Round(Base.G + (Target.G - Base.G) * Amount);
  Result.B := Round(Base.B + (Target.B - Base.B) * Amount);
  Result.A := Base.A;
end;

function Shade(const Base: TPIXEL_RGBA; Brightness: Double): TPIXEL_RGBA;
begin
  Result.R := Min(255, Round(Base.R * Brightness));
  Result.G := Min(255, Round(Base.G * Brightness));
  Result.B := Min(255, Round(Base.B * Brightness));
  Result.A := Base.A;
end;

function Point2(X, Y: Double): TWalkPoint;
begin
  Result.X := X;
  Result.Y := Y;
end;

procedure TWalkRaster.Clear(Width, Height: Integer);
begin
  FWidth := Width;
  FHeight := Height;
  SetLength(FPixels, Width * Height);
  FillChar(FPixels[0], Length(FPixels) * SizeOf(TPIXEL_RGBA), 0);
end;

procedure TWalkRaster.Blend(Pixel: PPIXEL_RGBA; const Ink: TPIXEL_RGBA; Alpha: Integer);
var
  Prev, Total: Integer;
begin
  if Alpha <= 0 then Exit;
  if (Alpha >= 255) or (Pixel^.A = 0) then
  begin
    Pixel^ := Ink;
    Pixel^.A := Alpha;
    Exit;
  end;
  Prev := (Pixel^.A * (255 - Alpha) + 127) div 255;
  Total := Alpha + Prev;
  Pixel^.R := (Integer(Ink.R) * Alpha + Pixel^.R * Prev + Total div 2) div Total;
  Pixel^.G := (Integer(Ink.G) * Alpha + Pixel^.G * Prev + Total div 2) div Total;
  Pixel^.B := (Integer(Ink.B) * Alpha + Pixel^.B * Prev + Total div 2) div Total;
  Pixel^.A := Total;
end;

procedure TWalkRaster.Span(Y: Integer; Left, Right: Double; const Ink: TPIXEL_RGBA);
var
  StartX, StopX, Row, X: Integer;
  P: PPIXEL_RGBA;
begin
  if (Ink.A = 0) or (Y < 0) or (Y >= FHeight) then Exit;
  Left := Max(0, Left);
  Right := Min(FWidth, Right);
  if Right <= Left then Exit;
  Row := Y * FWidth;
  if Right - Left < 1 then
  begin
    StartX := Floor(Left);
    if Right <= StartX + 1 then
    begin
      Blend(@FPixels[Row + StartX], Ink, Round(Ink.A * (Right - Left)));
      Exit;
    end;
  end;
  StartX := Ceil(Left);
  StopX := Floor(Right);
  if Left < StartX then
    Blend(@FPixels[Row + StartX - 1], Ink, Round(Ink.A * (StartX - Left)));
  if Right > StopX then
    Blend(@FPixels[Row + StopX], Ink, Round(Ink.A * (Right - StopX)));
  if StopX <= StartX then Exit;
  P := @FPixels[Row + StartX];
  if Ink.A = 255 then
    for X := StartX to StopX - 1 do
    begin
      P^ := Ink;
      Inc(P);
    end
  else
    for X := StartX to StopX - 1 do
    begin
      Blend(P, Ink, Ink.A);
      Inc(P);
    end;
end;

procedure TWalkRaster.Polygon(const Vertices: array of TWalkPoint; const Ink: TPIXEL_RGBA);
var
  Top, Bottom, Lo, Hi, SampleY, X: Double;
  Left, Right: Double;
  I, J, Y, Hits: Integer;
  RowInk: TPIXEL_RGBA;
begin
  if (Length(Vertices) < 3) or (Ink.A = 0) then Exit;
  Top := Vertices[0].Y;
  Bottom := Top;
  for I := 1 to High(Vertices) do
  begin
    Top := Min(Top, Vertices[I].Y);
    Bottom := Max(Bottom, Vertices[I].Y);
  end;
  RowInk := Ink;
  // 景観の図形は凸形状。外周の交点 2 つで走査行を塗る。
  for Y := Floor(Max(0, Top)) to Ceil(Min(FHeight, Bottom)) - 1 do
  begin
    Lo := Max(Y, Top);
    Hi := Min(Y + 1, Bottom);
    SampleY := (Lo + Hi) * 0.5;
    Left := FWidth;
    Right := 0;
    Hits := 0;
    J := High(Vertices);
    for I := 0 to High(Vertices) do
    begin
      if (Vertices[I].Y > SampleY) <> (Vertices[J].Y > SampleY) then
      begin
        X := Vertices[I].X + (Vertices[J].X - Vertices[I].X) *
          (SampleY - Vertices[I].Y) / (Vertices[J].Y - Vertices[I].Y);
        Left := Min(Left, X);
        Right := Max(Right, X);
        Inc(Hits);
      end;
      J := I;
    end;
    if Hits >= 2 then
    begin
      RowInk.A := Round(Ink.A * (Hi - Lo));
      Span(Y, Left, Right, RowInk);
    end;
  end;
end;

procedure TWalkRaster.AverageExposure(const Before, After: TWalkRaster);
var
  I, A0, A1, A2, Total: Integer;
  Center, Prev, Next: TPIXEL_RGBA;
begin
  for I := 0 to High(FPixels) do
  begin
    Center := FPixels[I];
    Prev := Before.FPixels[I];
    Next := After.FPixels[I];
    A0 := 2 * Integer(Center.A);
    A1 := Prev.A;
    A2 := Next.A;
    Total := A0 + A1 + A2;
    if Total = 1020 then
    begin
      FPixels[I].R := (2 * Integer(Center.R) + Prev.R + Next.R + 2) shr 2;
      FPixels[I].G := (2 * Integer(Center.G) + Prev.G + Next.G + 2) shr 2;
      FPixels[I].B := (2 * Integer(Center.B) + Prev.B + Next.B + 2) shr 2;
    end
    else if Total >= 2 then
    begin
      FPixels[I].R := (Center.R * A0 + Prev.R * A1 + Next.R * A2 + Total div 2) div Total;
      FPixels[I].G := (Center.G * A0 + Prev.G * A1 + Next.G * A2 + Total div 2) div Total;
      FPixels[I].B := (Center.B * A0 + Prev.B * A1 + Next.B * A2 + Total div 2) div Total;
      FPixels[I].A := (Total + 2) shr 2;
    end
    else
      FPixels[I] := Default(TPIXEL_RGBA);
  end;
end;

function TWalkRaster.Data: PPIXEL_RGBA;
begin
  Result := @FPixels[0];
end;

end.
