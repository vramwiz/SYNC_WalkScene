program WalkScene_RenderTests;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// AviUtl2 の画像受け取りを再現し、本番 AUF2 の登録と描画を検査する。

{$APPTYPE CONSOLE}
{$R+}{$Q+}

uses
  System.SysUtils, System.Math, System.Diagnostics, Winapi.Windows, Vcl.Imaging.pngimage,
  AviUtl2FilterTypes in '..\Source\Lib\AviUtl2FilterTypes.pas',
  WalkScene_Settings in '..\Source\Common\WalkScene_Settings.pas';

type
  TGetTable = function: PFILTER_PLUGIN_TABLE; cdecl;
  TInitialize = function(Version: Cardinal): Byte; cdecl;
  TRequired = function: Cardinal; cdecl;
  TUninitialize = procedure; cdecl;
  TPixels = array of TPIXEL_RGBA;
  TOptions = array[0..Ord(High(TWalkPreset)) + 1] of TFILTER_ITEM_SELECT_ITEM;
  POptions = ^TOptions;

var
  Table: PFILTER_PLUGIN_TABLE;
  Preset, Direction: PFILTER_ITEM_SELECT;
  Tracks: array[TWalkTrack] of PFILTER_ITEM_TRACK;
  Background: PFILTER_ITEM_CHECK;
  Video: TFILTER_PROC_VIDEO;
  Scene: TSCENE_INFO;
  Obj: TOBJECT_INFO;
  Captured: TPixels;
  OutputCalls, InputCalls, OutputWidth, OutputHeight: Integer;
  ImageDirectory: string;

procedure Check(Condition: Boolean; const MessageText: string);
begin
  if not Condition then raise Exception.Create(MessageText);
end;

function ColorDifference(const A, B: TPIXEL_RGBA): Integer;
begin
  Result := Abs(Integer(A.R) - B.R) + Abs(Integer(A.G) - B.G) + Abs(Integer(A.B) - B.B);
end;

procedure GetImage(Buffer: PPIXEL_RGBA); cdecl;
begin
  Inc(InputCalls);
end;

procedure SetImage(Buffer: PPIXEL_RGBA; Width, Height: Integer); cdecl;
begin
  Inc(OutputCalls);
  OutputWidth := Width;
  OutputHeight := Height;
  SetLength(Captured, Width * Height);
  Move(Buffer^, Captured[0], Length(Captured) * SizeOf(TPIXEL_RGBA));
end;

function Same(const A, B: TPixels): Boolean;
begin
  Result := (Length(A) = Length(B)) and
    CompareMem(@A[0], @B[0], Length(A) * SizeOf(TPIXEL_RGBA));
end;

function Draw(Time: Double): TPixels;
var
  Calls: Integer;
begin
  Obj.Time := Time;
  Calls := OutputCalls;
  Check(Table^.Func_Proc_Video(@Video) = 1, 'Production render failed');
  Check(OutputCalls = Calls + 1, 'Unexpected output callback count');
  Result := Copy(Captured);
end;

procedure SavePNG(const Pixels: TPixels; const Name: string);
var
  PNG: TPngImage;
  X, Y, I: Integer;
  Row: PByte;
begin
  if ImageDirectory = '' then Exit;
  PNG := TPngImage.CreateBlank(COLOR_RGBALPHA, 8, OutputWidth, OutputHeight);
  try
    for Y := 0 to OutputHeight - 1 do
    begin
      Row := PNG.Scanline[Y];
      for X := 0 to OutputWidth - 1 do
      begin
        I := Y * OutputWidth + X;
        Row[X * 3] := Pixels[I].B;
        Row[X * 3 + 1] := Pixels[I].G;
        Row[X * 3 + 2] := Pixels[I].R;
        PNG.AlphaScanline[Y]^[X] := Pixels[I].A;
      end;
    end;
    PNG.SaveToFile(ImageDirectory + Name + '.png');
  finally
    PNG.Free;
  end;
end;

procedure CheckOptions(Item: PFILTER_ITEM_SELECT; const Name: string; const Names: array of PWideChar);
var
  I: Integer;
begin
  Check((string(Item^.ItemType) = 'select') and (string(Item^.Name) = Name) and
    (Item^.Value = 0) and (Item^.List <> nil), 'Invalid selector: ' + Name);
  for I := 0 to High(Names) do
    Check((string(POptions(Item^.List)^[I].Name) = string(Names[I])) and
      (POptions(Item^.List)^[I].Value = I), 'Invalid selector option: ' + Name);
  Check(POptions(Item^.List)^[Length(Names)].Name = nil, 'Selector is missing a terminator');
end;

procedure BindItems;
var
  Item: PPointer;
  Track: TWalkTrack;
begin
  Item := PPointer(Table^.Items);
  Preset := Item^;
  Inc(Item);
  Direction := Item^;
  Inc(Item);
  CheckOptions(Preset, '景観プリセット', WALK_PRESET_NAMES);
  CheckOptions(Direction, '移動方向', WALK_DIRECTION_NAMES);
  for Track := Low(TWalkTrack) to High(TWalkTrack) do
  begin
    Tracks[Track] := Item^;
    with Tracks[Track]^ do
      Check((string(ItemType) = 'track') and (string(Name) = string(WALK_TRACKS[Track].Name)) and
        (Value = WALK_TRACKS[Track].DefaultValue) and (S = WALK_TRACKS[Track].MinValue) and
        (E = WALK_TRACKS[Track].MaxValue) and (Step = 1),
        'Invalid numeric track');
    Inc(Item);
  end;
  Background := Item^;
  Check((string(Background^.ItemType) = 'check') and
    (string(Background^.Name) = '背景あり') and (Background^.Value = 1), 'Invalid background control');
  Inc(Item);
  Check(Item^ = nil, 'Expected exactly eleven controls');
end;

procedure CheckPresets;
var
  A, B, Transparent, SideStart: TPixels;
  P: TPIXEL_RGBA;
  Current, Previous: TWalkPreset;
  Images: array[TWalkPreset] of TPixels;
begin
  for Current := Low(TWalkPreset) to High(TWalkPreset) do
  begin
    Preset^.Value := Ord(Current);
    A := Draw(0);
    B := Draw(1.6);
    Check(not Same(A, B), 'Preset does not move: ' + string(WALK_PRESET_NAMES[Current]));
    for P in A do Check(P.A = 255, 'Default background must be opaque');
    for Previous := Low(TWalkPreset) to Current do
      if Previous <> Current then
        Check(not Same(A, Images[Previous]), 'Presets must look different');
    Images[Current] := A;
    Tracks[wtSeed]^.Value := 42;
    Check(not Same(A, Draw(0)), 'Seed does not change preset: ' + string(WALK_PRESET_NAMES[Current]));
    Tracks[wtSeed]^.Value := WALK_TRACKS[wtSeed].DefaultValue;
    SavePNG(A, Format('%.2d', [Ord(Current)]));
    SavePNG(B, Format('%.2d_motion', [Ord(Current)]));
    Background^.Value := 0;
    Transparent := Draw(0);
    Check(Transparent[Round(OutputHeight * 0.42) * OutputWidth + OutputWidth div 2].A = 0,
      'Distant opening must be transparent');
    Check(Transparent[(OutputHeight - 1) * OutputWidth + OutputWidth div 2].A = 255,
      'Near ground must remain opaque');
    SavePNG(Transparent, Format('%.2d_transparent', [Ord(Current)]));
    Background^.Value := 1;
    for var Lateral := wdRight to wdLeft do
    begin
      Direction^.Value := Ord(Lateral);
      SideStart := Draw(0);
      Check(not Same(A, SideStart), 'Lateral layout is the same as the axial layout');
      Check(not Same(SideStart, Draw(0.75)), 'Preset has no lateral movement');
    end;
    Direction^.Value := Ord(wdNear);
  end;
  Preset^.Value := Ord(wpRoad);
  Writeln('PASS: ten distinct presets, opaque and transparent output, moving scenery');
end;

procedure CheckForeground;
var
  Centered, LeftRoad, RightRoad: TPixels;
  Layout: TWalkPreset;
  WidthValue, CenterX, Row, Probe, Horizon: Integer;

  function GreenTone(const Pixel: TPIXEL_RGBA): Integer;
  begin
    // 影で暗くなる路肩は明度よりも、アスファルトとの色味の差で判別する。
    Result := Integer(Pixel.G) - Pixel.B;
  end;

begin
  CenterX := Scene.Width div 2;
  Horizon := Floor(Scene.Height * 0.42);
  for Layout := wpRoad to wpOffice do
  begin
    Preset^.Value := Ord(Layout);
    for WidthValue in [45, 100, 200] do
    begin
      Tracks[wtWidth]^.Value := WidthValue;
      Tracks[wtForeground]^.Value := 0;
      Centered := Draw(0);
      Tracks[wtForeground]^.Value := -100;
      LeftRoad := Draw(0);
      Tracks[wtForeground]^.Value := 100;
      RightRoad := Draw(0);
      for Row := Floor(Scene.Height * 0.78) to Floor(Scene.Height * 0.92) do
      begin
        Probe := Row * Scene.Width + CenterX;
        Check((ColorDifference(LeftRoad[Probe], Centered[Probe]) > 35) and
          (ColorDifference(RightRoad[Probe], Centered[Probe]) > 35),
          'A foreground sidewalk must cover the centre at both offsets');
      end;
      if (Layout = wpRoad) and (WidthValue = 100) then
      begin
        Probe := Floor(Scene.Height * 0.83) * Scene.Width;
        Check((GreenTone(LeftRoad[Probe + CenterX div 2]) <
          GreenTone(RightRoad[Probe + CenterX div 2])) and
          (GreenTone(RightRoad[Probe + CenterX + CenterX div 2]) <
          GreenTone(LeftRoad[Probe + CenterX + CenterX div 2])),
          'Foreground slider moves the road in the wrong direction');
        Probe := Horizon * Scene.Width + CenterX;
        Check(CompareMem(@LeftRoad[Probe], @RightRoad[Probe], SizeOf(TPIXEL_RGBA)),
          'Horizontal offset disturbed the vanishing point');
        SavePNG(Centered, 'foreground_center');
        SavePNG(LeftRoad, 'foreground_left');
        SavePNG(RightRoad, 'foreground_right');
      end;
    end;
  end;
  Tracks[wtWidth]^.Value := WALK_TRACKS[wtWidth].DefaultValue;
  Tracks[wtForeground]^.Value := WALK_TRACKS[wtForeground].DefaultValue;
  Preset^.Value := Ord(wpRoad);
  Writeln('PASS: sidewalks at frame centre, left/centre/right alignment, fixed vanishing point and width range');
end;

procedure CheckForegroundHeight;
const
  DASH_Z = 6.14;
var
  Reference, Adjusted: TPixels;
  Layout: TWalkPreset;
  Amount, CenterX, Horizon, NearGround, DashY, NeutralDashY: Integer;
  EyeHeight: Double;
begin
  CenterX := Scene.Width div 2;
  Horizon := Floor(Scene.Height * 0.42) * Scene.Width + CenterX;
  NearGround := (Scene.Height - 1) * Scene.Width + CenterX;
  Background^.Value := 0;
  for Layout := Low(TWalkPreset) to High(TWalkPreset) do
  begin
    Preset^.Value := Ord(Layout);
    Tracks[wtForegroundHeight]^.Value := 0;
    Reference := Draw(0);
    for Amount in [-100, 100] do
    begin
      Tracks[wtForegroundHeight]^.Value := Amount;
      Adjusted := Draw(0);
      Check(not Same(Reference, Adjusted), 'Height did not affect a preset');
      Check((Adjusted[Horizon].A = 0) and (Adjusted[NearGround].A = 255),
        'Height adjustment moved the vanishing point or broke the foreground');
    end;
  end;
  Background^.Value := 1;
  Preset^.Value := Ord(wpRoad);
  for Amount in [-100, 0, 100] do
  begin
    Tracks[wtForegroundHeight]^.Value := Amount;
    Tracks[wtForeground]^.Value := WALK_TRACKS[wtForeground].DefaultValue;
    SavePNG(Draw(0), 'height_' + IntToStr(Amount));
    Tracks[wtForeground]^.Value := 0;
    Adjusted := Draw(0);
    EyeHeight := 1.55 - Amount * 0.0075;
    DashY := Floor(Scene.Height * (0.42 + EyeHeight * 0.76 / DASH_Z));
    Check(Adjusted[DashY * Scene.Width + CenterX].R > 160,
      'Height moved the road marking in the wrong direction');
    NeutralDashY := Floor(Scene.Height * (0.42 + 1.55 * 0.76 / DASH_Z));
    if Amount <> 0 then
      Check(Adjusted[NeutralDashY * Scene.Width + CenterX].R < 160,
        'Adjusted road marking remained at the neutral height');
  end;
  Tracks[wtForegroundHeight]^.Value := 0;
  Tracks[wtForeground]^.Value := WALK_TRACKS[wtForeground].DefaultValue;
  Writeln('PASS: foreground height, all ten presets, fixed vanishing point and intact foreground alpha');
end;

procedure CheckSideProfiles;
const
  DASH_Z = 5.695;
  DASH_X = 1.285;
  DEFAULT_EYE_X = 4.0;
  T = 0.65;
  DISTANCE_TRAVELLED = 2.25 * T;
var
  A, B: TPixels;
  Layout: TWalkPreset;
  D: TWalkDirection;
  X, Y, RoadRow, WalkwayRow: Integer;
  Shift, Scale: Double;
begin
  for Layout := Low(TWalkPreset) to High(TWalkPreset) do
  begin
    Preset^.Value := Ord(Layout);
    Direction^.Value := Ord(wdRight);
    A := Draw(0);
    SavePNG(A, Format('side_%.2d', [Ord(Layout)]));
    Direction^.Value := Ord(wdLeft);
    Check(Same(A, Draw(0)), 'Side directions do not share an initial layout');
    Tracks[wtDensity]^.Value := 0;
    A := Draw(0);
    Background^.Value := 0;
    B := Draw(0);
    if Layout in [wpSchool, wpTunnel, wpPedestrianTunnel] then
      Check(Same(A, B), 'Closed room should remain opaque')
    else
      Check((B[Scene.Width div 2].A = 0) and
        (B[(Scene.Height - 1) * Scene.Width + Scene.Width div 2].A = 255),
        'Side composition did not preserve sky transparency and ground');
    Background^.Value := 1;
    Tracks[wtDensity]^.Value := WALK_TRACKS[wtDensity].DefaultValue;
  end;
  Preset^.Value := Ord(wpRoad);
  A := Draw(0);
  RoadRow := Floor(Scene.Height * 0.72) * Scene.Width;
  WalkwayRow := Floor(Scene.Height * 0.90) * Scene.Width;
  for X := 0 to Scene.Width - 1 do
    Check((A[RoadRow + X].R < 120) and (A[WalkwayRow + X].R > 120),
      'Road or sidewalk is not a horizontal band');
  Scale := Scene.Height * 0.76 / DASH_Z;
  Y := Floor(Scene.Height * 0.42 + 1.55 * Scale);
  X := Floor(Scene.Width * 0.5 + (DASH_X - DEFAULT_EYE_X) * Scale);
  Check(A[Y * Scene.Width + X].R > 160, 'Side road marking is not visible');
  for D := wdRight to wdLeft do
  begin
    Direction^.Value := Ord(D);
    B := Draw(T);
    Shift := DISTANCE_TRAVELLED;
    if D = wdLeft then Shift := -Shift;
    X := Floor(Scene.Width * 0.5 + (DASH_X - DEFAULT_EYE_X + Shift) * Scale);
    Check((B[Y * Scene.Width + X].R > 160) and (A[Y * Scene.Width + X].R < 160),
      'Side road marking did not move along the same row in the selected direction');
    SavePNG(B, 'direction_' + IntToStr(Ord(D)));
  end;
  Tracks[wtSpeed]^.Value := 0;
  Check(Same(A, Draw(118.24)), 'Side movement did not stop at speed 0');
  Tracks[wtSpeed]^.Value := 100;
  B := Draw(1.8);
  Check(not Same(B, Draw(1.0E9)), 'Long side scene did not progress');
  Check(Same(B, Draw(1.8)), 'Side scene changes after seeking');
  Direction^.Value := Ord(wdNear);
  Writeln('PASS: side profiles, horizontal bands, signed lateral motion, alpha, and timeline seeking');
end;

procedure CheckPresetDetails;
const
  WALL_Z = 3.962;
  LAMP_Z = 2.812;
  EYE_X = 0.35;
var
  A, B, C: TPixels;
  DirectionValue: TWalkDirection;
  Width, Row, I, NearX, GapX, Sparse, Dense: Integer;
  Scale, WorldX: Double;
begin
  Width := Scene.Width;
  Scene.Width := 1536;
  Preset^.Value := Ord(wpPedestrianTunnel);
  Direction^.Value := Ord(wdRight);
  A := Draw(0);
  Scale := Scene.Height * 0.76 / LAMP_Z;
  Row := Floor(Scene.Height * 0.42 + (1.55 - 2.581) * Scale) * Scene.Width;
  for I := -2 to 0 do
  begin
    WorldX := I * 5 + 2.5;
    NearX := Floor(Scene.Width * 0.5 + (WorldX - EYE_X) * Scale);
    GapX := Floor(Scene.Width * 0.5 + (WorldX + 2.5 - EYE_X) * Scale);
    if NearX < 0 then Continue;
    Check((A[Row + NearX].R >= 240) and (A[Row + GapX].R < 192),
      'Pedestrian tunnel fluorescent lights are not spaced uniformly');
  end;
  Scale := Scene.Height * 0.76 / WALL_Z;
  Row := Floor(Scene.Height * 0.42 + (1.55 - 0.72) * Scale) * Scene.Width;
  NearX := Floor(Scene.Width * 0.5 + (2.72 - EYE_X) * Scale);
  GapX := Floor(Scene.Width * 0.5 + (5.18 - EYE_X) * Scale);
  Check(A[Row + NearX].R > A[Row + GapX].R + 25, 'Tunnel shadows between lights are missing');
  Scene.Width := Width;

  Preset^.Value := Ord(wpEmbankment);
  Row := Floor(Scene.Height * 0.82) * Scene.Width;
  Direction^.Value := Ord(wdNear);
  A := Draw(0);
  Check((A[Row + 8].B > A[Row + 8].R) and
    (A[Row + Scene.Width - 9].G > A[Row + Scene.Width - 9].B), 'Axial river bank has the wrong orientation');
  for DirectionValue := wdRight to wdLeft do
  begin
    Direction^.Value := Ord(DirectionValue);
    A := Draw(0.36);
    for I := 0 to Scene.Width - 1 do
      Check(A[Row + I].B > A[Row + I].R, 'Side river does not cover the foreground');
  end;

  Preset^.Value := Ord(wpOffice);
  for DirectionValue in [wdNear, wdRight] do
  begin
    Direction^.Value := Ord(DirectionValue);
    Tracks[wtDensity]^.Value := 0;
    A := Draw(0);
    Tracks[wtDensity]^.Value := 28;
    B := Draw(0);
    Tracks[wtDensity]^.Value := 100;
    C := Draw(0);
    Sparse := 0;
    Dense := 0;
    for I := 0 to High(A) do
    begin
      if ColorDifference(A[I], B[I]) > 16 then Inc(Sparse);
      if ColorDifference(A[I], C[I]) > 16 then Inc(Dense);
    end;
    Check(Dense > Sparse + Scene.Width * 2, 'Office density does not add enough visible buildings');
    SavePNG(C, 'office_density100_' + IntToStr(Ord(DirectionValue)));
  end;

  Tracks[wtDensity]^.Value := WALK_TRACKS[wtDensity].DefaultValue;
  Preset^.Value := Ord(wpRoad);
  Direction^.Value := Ord(wdNear);
  Writeln('PASS: pedestrian tunnel light spacing and shadows, river orientation, and office density');
end;

procedure CheckMotion;
const
  T = 0.65;
  DASH_Z = 6.14;
  TRAVEL = 2.25 * T;
  DEFAULT_EYE_X = 4.0;
var
  A, B: TPixels;
  D: TWalkDirection;
  X, Y: Integer;
  Z: Double;
begin
  A := Draw(0);
  for D := wdNear to wdFar do
  begin
    Direction^.Value := Ord(D);
    Check(Same(A, Draw(0)), 'Directions must share the first frame');
    B := Draw(T);
    Z := DASH_Z;
    if D = wdNear then Z := Z - TRAVEL else Z := Z + TRAVEL;
    X := Floor(Scene.Width * 0.5 - DEFAULT_EYE_X * Scene.Height * 0.76 / Z);
    Y := Floor(Scene.Height * 0.42 + 1.55 * Scene.Height * 0.76 / Z);
    Check((B[Y * Scene.Width + X].R > 160) and (A[Y * Scene.Width + X].R < 160),
      'Projected dash moved in the wrong direction: ' + string(WALK_DIRECTION_NAMES[D]));
    SavePNG(B, 'direction_' + IntToStr(Ord(D)));
  end;
  Direction^.Value := Ord(wdNear);
  A := Draw(1.2);
  Tracks[wtSpeed]^.Value := 50;
  Check(Same(A, Draw(2.4)), 'Motion is not proportional to speed');
  Tracks[wtSpeed]^.Value := 0;
  A := Draw(0);
  Check(Same(A, Draw(118.24)), 'Speed 0 did not stop motion');
  Tracks[wtBlur]^.Value := 100;
  Check(Same(A, Draw(118.24)), 'Stopped motion is blurred');
  Tracks[wtSpeed]^.Value := 100;
  Background^.Value := 0;
  A := Draw(1.2);
  SavePNG(A, 'blur_on');
  Check(Same(A, Draw(1.2)), 'Blur samples are unstable');
  Tracks[wtBlur]^.Value := 0;
  B := Draw(1.2);
  SavePNG(B, 'blur_off');
  Check(not Same(A, B), 'Blur control did not affect the image');
  Check((A[Scene.Width div 2].A = 0) and (B[Scene.Width div 2].A = 0),
    'Blur contaminated unobstructed sky');
  Background^.Value := 1;
  Writeln('PASS: signed movement, 100/50 speed ratio, stop, and premultiplied exposure');
end;

procedure CheckSettingsAndInputs;
var
  A, B: TPixels;
  Track: TWalkTrack;
  Calls, OriginalWidth: Integer;
  UserData: Pointer;
begin
  A := Draw(1.2);
  UserData := Video.UserData;
  Video.UserData := Table^.Func_Create(2);
  Check(Video.UserData <> nil, 'Cannot create a second object instance');
  try
    B := Draw(1.2);
    Check(Same(A, B), 'Same seed rendered differently across instances');
  finally
    Table^.Func_Destroy(2, Video.UserData);
    Video.UserData := UserData;
  end;
  for Track := wtWidth to wtDistance do
  begin
    Tracks[Track]^.Value := TRACKS[Track]^.S;
    Check(not Same(A, Draw(1.2)), 'Setting did not affect the image: ' +
      string(WALK_TRACKS[Track].Name));
    Tracks[Track]^.Value := WALK_TRACKS[Track].DefaultValue;
    Check(Same(A, Draw(1.2)), 'Timeline seeking or setting restore changed the image');
  end;
  Check(Same(Draw(0), Draw(NaN)), 'Invalid time fallback failed');
  B := Draw(1.0E9);
  Check(Length(B) = Scene.Width * Scene.Height, 'Long timeline did not render');

  OriginalWidth := Scene.Width;
  Check((OutputWidth = OriginalWidth) and (OutputHeight = Scene.Height) and
    (InputCalls = 0), 'Generator did not use the scene size independently of source input');
  Calls := OutputCalls;
  Scene.Width := -1;
  Check(Table^.Func_Proc_Video(@Video) = 0, 'Negative dimensions accepted');
  Scene.Width := 8193;
  Check(Table^.Func_Proc_Video(@Video) = 0, 'Oversized dimensions accepted');
  Check(Table^.Func_Proc_Video(nil) = 0, 'Missing video record accepted');
  Check(OutputCalls = Calls, 'Invalid video input emitted an image');
  Scene.Width := OriginalWidth;
  Video.Scene := nil;
  B := Draw(0);
  Check((OutputWidth = Obj.Width) and (OutputHeight = Obj.Height),
    'Object dimension fallback did not render');
  Video.Scene := @Scene;
  Writeln('PASS: seed and seek determinism, width, density, distance, dimensions and input validation');
end;

procedure Benchmark;
var
  Clock: TStopwatch;
  I, Amount: Integer;
  Time: Double;
begin
  Scene.Width := 1920;
  Scene.Height := 1080;
  for Amount in [0, 100] do
  begin
    Tracks[wtBlur]^.Value := Amount;
    Obj.Time := 0;
    Check(Table^.Func_Proc_Video(@Video) = 1, 'Benchmark warm-up failed');
    Clock := TStopwatch.StartNew;
    for I := 1 to 30 do
    begin
      Obj.Time := I / 30;
      Check(Table^.Func_Proc_Video(@Video) = 1, 'Benchmark render failed');
    end;
    Clock.Stop;
    Time := Clock.Elapsed.TotalMilliseconds / 30;
    Writeln(Format('1080p blur %d: %.2f ms/frame (includes RGBA copy)', [Amount, Time]));
  end;
end;

var
  Module: HMODULE;
  GetTable: TGetTable;
  Initialize: TInitialize;
  Uninitialize: TUninitialize;
  Required: TRequired;
begin
  try
    if ParamCount > 1 then
    begin
      ImageDirectory := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(2)));
      ForceDirectories(ImageDirectory);
    end;
    Module := LoadLibrary(PWideChar(ExpandFileName(ParamStr(1))));
    if Module = 0 then RaiseLastOSError;
    try
      GetTable := GetProcAddress(Module, 'GetFilterPluginTable');
      Initialize := GetProcAddress(Module, 'InitializePlugin');
      Uninitialize := GetProcAddress(Module, 'UninitializePlugin');
      Required := GetProcAddress(Module, 'RequiredVersion');
      Check(Assigned(GetTable) and Assigned(Initialize) and Assigned(Required) and
        Assigned(Uninitialize), 'Missing AUF2 exports');
      Check((Required() = 2011600) and (Initialize(2011500) = 0) and
        (Initialize(2011600) = 1), 'Invalid minimum host version');
      try
        Table := GetTable();
        Check((Table <> nil) and (string(Table^.Name) = '歩行演出') and
          (string(Table^.Label_) = 'SYNC'), 'Invalid object registration');
        Check((Table^.Flag = FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA) and
          not Assigned(Table^.Func_Proc_Audio), 'Expected a silent video input object');
        BindItems;
        Scene.Width := 640;
        Scene.Height := 360;
        Obj.Width := 72;
        Obj.Height := 48;
        Video.Object_ := @Obj;
        Video.Scene := @Scene;
        Video.GetImageData := GetImage;
        Video.SetImageData := SetImage;
        Video.UserData := Table^.Func_Create(1);
        Check(Video.UserData <> nil, 'Object creation failed');
        try
          CheckPresets;
          CheckForeground;
          CheckForegroundHeight;
          CheckSideProfiles;
          CheckPresetDetails;
          CheckMotion;
          CheckSettingsAndInputs;
          Benchmark;
        finally
          Table^.Func_Destroy(1, Video.UserData);
        end;
      finally
        Uninitialize();
      end;
    finally
      FreeLibrary(Module);
    end;
  except
    on E: Exception do
    begin
      Writeln(ErrOutput, 'FAIL: ', E.Message);
      Halt(1);
    end;
  end;
end.
