unit WalkScene_Renderer;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// オブジェクト内の秒数から視点を求め、背景レイヤーを時刻に依存して描画する。

interface

uses AviUtl2FilterTypes, WalkScene_Settings, WalkScene_Raster;

type
  TWalkRenderer = class
  private
    FFrame, FBefore, FAfter: TWalkRaster;
    procedure DrawFrame(Raster: TWalkRaster; Width, Height: Integer; Time: Double;
      const Settings: TWalkSettings);
  public
    constructor Create;
    destructor Destroy; override;
    // 検証済みのシーン寸法とローカル時刻を受け取る。RGBA は次の描画まで描画器が保持する。
    function Render(Width, Height: Integer; Time: Double; const Settings: TWalkSettings): PPIXEL_RGBA;
  end;

implementation

uses System.Math, System.SysUtils, WalkScene_Geometry, WalkScene_Landscape, WalkScene_SideView,
  WalkScene_PedestrianTunnel, WalkScene_Mountain, WalkScene_Embankment;

const
  WALK_SPEED = 2.25;
  WALK_DEFAULT_EYE_HEIGHT = 1.55;
  WALK_FOREGROUND_HEIGHT_SPAN = 0.75;
  WALK_TRAVEL_PERIOD = WALK_CELL * WALK_REPEAT_CELLS;

constructor TWalkRenderer.Create;
begin
  inherited;
  FFrame := TWalkRaster.Create;
end;

destructor TWalkRenderer.Destroy;
begin
  FAfter.Free;
  FBefore.Free;
  FFrame.Free;
  inherited;
end;

procedure TWalkRenderer.DrawFrame(Raster: TWalkRaster; Width, Height: Integer; Time: Double;
  const Settings: TWalkSettings);
var
  View: TWalkView;
  Palette: TWalkPalette;
  Travel, Z0, WidthScale, OffsetSpan: Double;
  First, Last, Index: Integer;
begin
  Raster.Clear(Width, Height);
  Palette := WALK_PALETTES[Settings.Preset];
  View.Raster := Raster;
  View.CenterX := Width * 0.5;
  View.Horizon := Height * 0.42;
  View.Focal := Height * 0.76;
  WidthScale := Settings.Width * 0.01;
  View.RoadHalf := Palette.HalfWidth * WidthScale;
  View.SidewalkWidth := Palette.SidewalkWidth * (0.7 + 0.3 * WidthScale);
  // 道路系は左右の歩道中央まで寄せる。小道や屋内は通路内で視点をずらす。
  if View.SidewalkWidth > 0 then
    OffsetSpan := View.RoadHalf + View.SidewalkWidth * 0.5
  else
    OffsetSpan := View.RoadHalf * 0.25;
  View.EyeX := -Settings.Foreground * 0.01 * OffsetSpan;
  // 正の値で手前の描画位置を上げる。投影中心は動かさない。
  View.EyeY := WALK_DEFAULT_EYE_HEIGHT - Settings.ForegroundHeight * 0.01 * WALK_FOREGROUND_HEIGHT_SPAN;
  View.Distance := Settings.Distance;
  View.Seed := Settings.Seed;
  View.FogColor := Color(Palette.Horizon);
  Travel := Time * (Settings.Speed * 0.01 * WALK_SPEED);
  if Settings.Direction in [wdRight, wdLeft] then
  begin
    View.Advance := 0;
    if Settings.Direction = wdRight then Travel := -Travel;
    case Settings.Preset of
      wpPedestrianTunnel: DrawPedestrianTunnelSide(View, Palette, Travel);
      wpEmbankment: DrawEmbankmentSide(View, Settings, Palette, Travel);
    else
      DrawSideView(View, Settings, Palette, Travel);
    end;
    Exit;
  end;
  if Settings.Direction = wdFar then Travel := -Travel;
  // 時刻だけから世界座標を求める。シークや前後の露光で状態を積算しない。
  View.Advance := Frac(Travel / WALK_TRAVEL_PERIOD) * WALK_TRAVEL_PERIOD;
  if Settings.Preset = wpPedestrianTunnel then
  begin
    DrawPedestrianTunnel(View, Palette, Settings.Background);
    Exit;
  end;
  if Settings.Background then DrawBackdrop(View, Settings.Preset, Palette);
  DrawGround(View, Settings.Preset, Palette);
  // 柵や建物の奥端が隣の区間にまたがる場合は手前の区間も評価する。
  First := Floor((View.Advance + WALK_NEAR) / WALK_CELL) - 1;
  Last := Floor((View.Advance + View.Distance) / WALK_CELL);
  for Index := Last downto First do
  begin
    Z0 := Index * WALK_CELL - View.Advance;
    case Settings.Preset of
      wpMountain: DrawMountainCell(View, Settings, Palette, Index, Z0);
      wpEmbankment: DrawEmbankmentCell(View, Settings, Palette, Index, Z0);
    else
      DrawLandscapeCell(View, Settings, Palette, Index, Z0);
    end;
  end;
end;

function TWalkRenderer.Render(Width, Height: Integer; Time: Double;
  const Settings: TWalkSettings): PPIXEL_RGBA;
var
  Offset: Double;
begin
  if IsNan(Time) or IsInfinite(Time) then Time := 0;
  Time := EnsureRange(Time, 0.0, 1.0E9);
  DrawFrame(FFrame, Width, Height, Time, Settings);
  if (Settings.Blur > 0) and (Settings.Speed > 0) then
  begin
    if FBefore = nil then FBefore := TWalkRaster.Create;
    if FAfter = nil then FAfter := TWalkRaster.Create;
    Offset := Settings.Blur * 0.00085;
    // 最初のフレームでも左右対称の露光にするため、連続景観を開始時刻の直前まで評価する。
    DrawFrame(FBefore, Width, Height, Time - Offset, Settings);
    DrawFrame(FAfter, Width, Height, Time + Offset, Settings);
    FFrame.AverageExposure(FBefore, FAfter);
  end
  else
  begin
    FreeAndNil(FBefore);
    FreeAndNil(FAfter);
  end;
  Result := FFrame.Data;
end;

end.
