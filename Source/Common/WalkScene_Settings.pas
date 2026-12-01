unit WalkScene_Settings;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 景観と移動の保存値、入力範囲、既定値を定義する。

interface

type
  // セレクター値は保存済みプロジェクトから復元される。景観の追加は末尾に行う。
  TWalkPreset = (wpRoad, wpResidential, wpShopping, wpOffice, wpCountry,
    wpMountain, wpSchool, wpTunnel, wpPedestrianTunnel, wpEmbankment);
  TWalkDirection = (wdNear, wdFar, wdRight, wdLeft);
  TWalkTrack = (wtSpeed, wtWidth, wtDensity, wtSeed, wtDistance, wtBlur, wtForeground,
    wtForegroundHeight);

  TWalkTrackSpec = record
    Name: PWideChar;
    DefaultValue, MinValue, MaxValue: Integer;
  end;

  // 描画開始時にホスト項目から取得した、検証済みの 1 フレーム分の設定。
  TWalkSettings = record
    Preset: TWalkPreset;
    Direction: TWalkDirection;
    Speed, Width, Foreground, ForegroundHeight, Density, Seed, Distance, Blur: Integer;
    Background: Boolean;
  end;

const
  WALK_MAX_DIMENSION = 8192;
  WALK_MAX_PIXELS = 16777216;

  WALK_PRESET_NAMES: array[TWalkPreset] of PWideChar = (
    '一本道', '住宅街', '商店街', 'ビル街', '田舎道', '山道', '学校の廊下',
    'トンネル（車用）', 'トンネル（歩行者用）', '土手');
  WALK_DIRECTION_NAMES: array[TWalkDirection] of PWideChar = ('手前', '奥', '右', '左');
  WALK_TRACKS: array[TWalkTrack] of TWalkTrackSpec = (
    (Name:'移動速度'; DefaultValue:100; MinValue:0; MaxValue:300),
    (Name:'道幅・通路幅'; DefaultValue:100; MinValue:45; MaxValue:200),
    (Name:'配置密度'; DefaultValue:65; MinValue:0; MaxValue:100),
    (Name:'乱数シード'; DefaultValue:1; MinValue:0; MaxValue:999999),
    (Name:'遠景の描画距離'; DefaultValue:75; MinValue:24; MaxValue:140),
    (Name:'モーションブラー量'; DefaultValue:0; MinValue:0; MaxValue:100),
    (Name:'手前の左右位置'; DefaultValue:-100; MinValue:-100; MaxValue:100),
    (Name:'手前の高さ'; DefaultValue:0; MinValue:-100; MaxValue:100));

implementation

end.
