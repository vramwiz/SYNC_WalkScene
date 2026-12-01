unit SYNC_WalkScene_FilterPlugin;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 背景メディアの登録と、インスタンスごとの描画資源の管理。

interface

uses AviUtl2FilterTypes;

const
  WALKSCENE_REQUIRED_VERSION = 2011600;

// DLL 所有の登録テーブルを返す。ホスト側で解放しない。
function GetWalkSceneFilterTable: PFILTER_PLUGIN_TABLE;

implementation

uses
  System.SysUtils, System.SyncObjs, Winapi.Windows, PluginFilterTable,
  WalkScene_Settings, WalkScene_Parameters, WalkScene_Renderer;

type
  TWalkSession = class
  private
    FLock: TCriticalSection;
    FRenderer: TWalkRenderer;
  public
    constructor Create;
    destructor Destroy; override;
    // SDK ポインターは呼び出し中に借用し、シーン寸法の RGBA をホストへ渡す。
    function Draw(Video: PFILTER_PROC_VIDEO; Width, Height: Integer): Byte;
  end;

var
  TableRegistered: Boolean;

constructor TWalkSession.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FRenderer := TWalkRenderer.Create;
end;

destructor TWalkSession.Destroy;
begin
  FRenderer.Free;
  FLock.Free;
  inherited;
end;

function TWalkSession.Draw(Video: PFILTER_PROC_VIDEO; Width, Height: Integer): Byte;
var
  Settings: TWalkSettings;
begin
  FLock.Acquire;
  try
    Settings := ReadWalkSceneSettings;
    Video^.SetImageData(FRenderer.Render(Width, Height, Video^.Object_^.Time, Settings),
      Width, Height);
    Result := 1;
  finally
    FLock.Release;
  end;
end;

function WalkCreate(EffectID: Int64): Pointer; cdecl;
begin
  Result := nil;
  try
    Result := TWalkSession.Create;
  except
    // インスタンス生成の失敗をホストへ伝える。
  end;
end;

procedure WalkDestroy(EffectID: Int64; UserData: Pointer); cdecl;
begin
  try
    TWalkSession(UserData).Free;
  except
    // Delphi 例外を DLL 境界の外へ送出しない。
  end;
end;

function WalkProcVideo(Video: PFILTER_PROC_VIDEO): Byte; cdecl;
var
  Width, Height: Integer;
begin
  Result := 0;
  if (Video = nil) or (Video^.Object_ = nil) or (Video^.UserData = nil) or
    not Assigned(Video^.SetImageData) then Exit;
  if Video^.Scene <> nil then
  begin
    Width := Video^.Scene^.Width;
    Height := Video^.Scene^.Height;
  end
  else
  begin
    Width := Video^.Object_^.Width;
    Height := Video^.Object_^.Height;
  end;
  if (Width <= 0) or (Height <= 0) or (Width > WALK_MAX_DIMENSION) or
    (Height > WALK_MAX_DIMENSION) or (Int64(Width) * Height > WALK_MAX_PIXELS) then Exit;
  try
    Result := TWalkSession(Video^.UserData).Draw(Video, Width, Height);
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_WalkScene render: ' + E.Message));
  end;
end;

function GetWalkSceneFilterTable: PFILTER_PLUGIN_TABLE;
begin
  if not TableRegistered then
  begin
    SetupPluginTable(FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA,
      '歩行演出', 'SYNC', '歩行演出 / SYNC_WalkScene v0.5.0', WalkProcVideo, nil);
    RegisterWalkSceneParameters;
    GetPluginTable^.Func_Create := WalkCreate;
    GetPluginTable^.Func_Destroy := WalkDestroy;
    TableRegistered := True;
  end;
  Result := GetPluginTable;
end;

end.
