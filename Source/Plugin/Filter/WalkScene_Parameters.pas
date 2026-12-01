unit WalkScene_Parameters;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// AviUtl2 の標準項目を登録し、各描画呼び出しの設定を値型へ写す。

interface

uses WalkScene_Settings;

// 登録項目は DLL が所有し、現在値はホストが更新する。
procedure RegisterWalkSceneParameters;
// ホストの現在値を検証して返す。保存値と UI は変更しない。
function ReadWalkSceneSettings: TWalkSettings;

implementation

uses System.Math, AviUtl2FilterTypes, PluginFilterTable;

var
  PresetItem, DirectionItem: TFILTER_ITEM_SELECT;
  PresetOptions: array[0..Ord(High(TWalkPreset)) + 1] of TFILTER_ITEM_SELECT_ITEM;
  DirectionOptions: array[0..Ord(High(TWalkDirection)) + 1] of TFILTER_ITEM_SELECT_ITEM;
  Tracks: array[TWalkTrack] of TFILTER_ITEM_TRACK;
  BackgroundItem: TFILTER_ITEM_CHECK;

procedure RegisterWalkSceneParameters;
var
  Preset: TWalkPreset;
  Direction: TWalkDirection;
  Track: TWalkTrack;
begin
  for Preset := Low(TWalkPreset) to High(TWalkPreset) do
  begin
    PresetOptions[Ord(Preset)].Name := WALK_PRESET_NAMES[Preset];
    PresetOptions[Ord(Preset)].Value := Ord(Preset);
  end;
  for Direction := Low(TWalkDirection) to High(TWalkDirection) do
  begin
    DirectionOptions[Ord(Direction)].Name := WALK_DIRECTION_NAMES[Direction];
    DirectionOptions[Ord(Direction)].Value := Ord(Direction);
  end;
  AddSelect(PresetItem, '景観プリセット', Ord(wpRoad), @PresetOptions[0]);
  AddSelect(DirectionItem, '移動方向', Ord(wdNear), @DirectionOptions[0]);
  for Track := Low(TWalkTrack) to High(TWalkTrack) do
    AddTrack(Tracks[Track], WALK_TRACKS[Track].Name, WALK_TRACKS[Track].DefaultValue,
      WALK_TRACKS[Track].MinValue, WALK_TRACKS[Track].MaxValue, 1);
  AddCheck(BackgroundItem, '背景あり', 1);
end;

function TrackValue(Track: TWalkTrack): Integer;
var
  Value: Double;
begin
  Value := Tracks[Track].Value;
  if IsNan(Value) or IsInfinite(Value) then
    Exit(WALK_TRACKS[Track].DefaultValue);
  Result := Round(EnsureRange(Value, WALK_TRACKS[Track].MinValue, WALK_TRACKS[Track].MaxValue));
end;

function ReadWalkSceneSettings: TWalkSettings;
begin
  Result.Preset := TWalkPreset(EnsureRange(PresetItem.Value, 0, Ord(High(TWalkPreset))));
  Result.Direction := TWalkDirection(EnsureRange(DirectionItem.Value, 0, Ord(High(TWalkDirection))));
  Result.Speed := TrackValue(wtSpeed);
  Result.Width := TrackValue(wtWidth);
  Result.Foreground := TrackValue(wtForeground);
  Result.ForegroundHeight := TrackValue(wtForegroundHeight);
  Result.Density := TrackValue(wtDensity);
  Result.Seed := TrackValue(wtSeed);
  Result.Distance := TrackValue(wtDistance);
  Result.Blur := TrackValue(wtBlur);
  Result.Background := BackgroundItem.Value <> 0;
end;

end.
