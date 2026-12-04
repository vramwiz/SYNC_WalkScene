# SYNC_WalkScene 作業ノート

## プロジェクト

- 作業フォルダーは `D:\DelphiProg\MyApp\SYNC_WalkScene`。Delphi プロジェクト名は `SYNC_WalkScene`、プラグインの登録名は「歩行演出」、グループは「SYNC」。
- `D:\DelphiProg\MyApp\SYNC_WeatherFX` の `note.md` から、ビルド、単体の DLL 登録、コメント・文字コード、本番 AUF2 の検査方針を引き継いだ。本番は `SYNC_WalkScene.dproj` / `SYNC_WalkScene.auf2` の 1 つ。
- 初期配置は「一本道」「手前」「移動速度 100」「背景あり」「手前の左右位置 -100」。消失点は画面中央の高さ 42%。疑似ワールドの高さ 1.55、配色、上限速度 300 は初期実装の値。
- `setup` は WalkScene の ZIP 作成バッチとカタログを保持する。利用手順は「setup/README.md」。

## ビルド

- Delphi 37.0 / Win64。IDE では `SYNC_WalkScene.dproj` を直接開く。
- プロジェクトルートで `rsvars.bat` を呼び、Debug と Release を順にビルドする。本番 AUF2 の更新と警告・エラー件数を確認する。
- 出力先は両構成共通で `C:\ProgramData\aviutl2\Plugin\SYNC_WalkScene\`。コピー元のビルドイベントが DLL から AUF2 を作成し、元の DLL を削除する。Release は RSM も削除する。DCU とデバッガーホストの設定はコピー元と同じ。
- ユニット追加時は `.dpr` の `in` と `.dproj` の `DCCReference` を更新し、必要なフォルダーを検索パスへ登録する。

```powershell
New-Item -ItemType Directory -Path 'C:\ProgramData\aviutl2\Plugin\SYNC_WalkScene' -Force | Out-Null
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_WalkScene.dproj /t:Rebuild /p:Config=Debug /p:Platform=Win64'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_WalkScene.dproj /t:Rebuild /p:Config=Release /p:Platform=Win64'
```

## ソース配置と保守

- `SYNC_WalkScene.dpr` は DLL のエクスポートと最低対応バージョンを担当する。
- `Source/Lib` の Delphi 用 SDK とテーブル登録ユニットは WeatherFX から継承した。
- `Source/Plugin/Filter` はメディアオブジェクト登録、ホストへの RGBA 出力、項目の値取得を扱う。
- `Source/Common` は設定、投影、景観、CPU ラスター、露光合成を扱う。ローカル時刻とシードから描画するため、エフェクト内のフレームを描く順序に依存しない。
- ホスト所有ポインターの有効範囲はコールバック中。画素バッファはエフェクトのインスタンスが保持する。DLL 境界で Delphi 例外を捕捉する。
- ユニット先頭に責務、公開処理には入出力や重要な副作用を書く。日本語を含む `.pas` / `.dpr` / `.ps1` は UTF-8 BOM 付き、CRLF にする。ユニットは約 1,500 行を目安に責務で分割する。

## 検査

```powershell
.\Tests\run_tests.ps1 -ImageDirectory .\Win64\Verification\Release\Images
```

検査 EXE は本番 AUF2 をロードし、公開関数、標準項目、8 景観、四方向、速度と停止、透明背景、ブラー、各トラック、シード再現性と時刻シークを検査する。`-PluginPath` で Debug の本番 AUF2 を指定できる。Debug と Release は出力先を共有するため、同時に比較するときは Release のビルド前に Debug の AUF2 を検査用フォルダーへコピーする。

通常の検査はコマンドラインで行う。IDE と AviUtl2 の画面操作はユーザーから明示依頼があるときに行い、コマンドラインの結果と区別して記録する。


### 初版の検査結果（2026-12-01）

- Win64 Debug / Release を MSBuild で Rebuild し、両構成とも警告 0、エラー 0。本番 AUF2 の検査が通過し、描画した 30 枚の画像の SHA-256 が両構成で一致した。
- Release の「一本道」を 1080p で 30 フレーム描画した参考値は、ブラー 0 で平均 4.86 ms、ブラー 100 で平均 21.84 ms。検査 EXE への RGBA コピーを含む。製品ホスト上の操作や再生速度は未確認。
- Setup の 5 ファイルと SDK・登録ユニットの 2 ファイルを、コピー元と SHA-256 で照合した。
- 見本画像は「Win64/Verification/Release/WalkScene_Presets.png」。ログは「Win64/BuildLogs」。

### 歩道を中央下に配置（2026-12-01、v0.2.0）

- 「手前の左右位置」を追加した。手前の横ずれは奥行きに反比例し、消失点は中央・高さ 42% のまま。道路系 4 景観に歩道幅、縁石、舗装目地を設定した。-100 では道路の右側の歩道、+100 では左側の歩道の中央に視点を置く。0 で車道中央の構図になる。小道・屋内の横ずれは通路の範囲内に収める。
- Win64 Debug / Release とも MSBuild で警告 0、エラー 0。本番 AUF2 の検査で左右寄せ、固定消失点、道幅 45・100・200 の歩道中心を確認した。33 枚の画像が両構成で一致し、検査した Release を標準出力先へ配置した。
- 左・中央・右の比較画像は「Win64/Verification/Release/WalkScene_Foreground.png」。

### 手前の高さ調整（2026-12-01、v0.3.0）

- 「手前の高さ」を追加した。範囲は -100～100、初期値は 0。正の値で手前が上がり、負の値で下がる。左右位置と組み合わせられ、消失点は中央・高さ 42% に固定する。
- Win64 Debug / Release の両構成で警告 0、エラー 0。本番 AUF2 で全 8 景観の高さの上下限と透過描画を検査した。両構成の 36 枚が一致し、高さ 0 の 33 枚は v0.2.0 の出力と一致した。検査済みの Release を標準出力先に配置した。
- 上下の比較画像は「Win64/Verification/v030/Release/WalkScene_Height.png」。

### 左右移動の横向き構図（2026-12-01、v0.4.0）

- 「右」「左」は横から見た専用構図で、車道と歩道の縁は画面を水平に横切る。木や建物は奥行きごとの列に配置し、屋内は窓・扉・柱が並ぶ側壁を描く。奥行きに応じた投影で、手前の舗装の模様が速く流れる。
- Win64 Debug / Release とも警告 0、エラー 0。本番 AUF2 で全 8 景観の左右移動、路面の水平な並び、透過、停止とシークを検査した。44 枚が両構成で一致し、前版で「手前」「奥」を描いた 34 枚と一致した。検査済みの Release を標準出力先に配置した。
- 横向き構図の見本は「Win64/Verification/v040/Release/WalkScene_SideView.png」。

### 景観の追加・配色調整（2026-12-01、v0.5.0）

- 既存の「トンネル」を「トンネル（車用）」に改名し、直後に「トンネル（歩行者用）」を追加した。歩行者用は波形鋼板のアーチ、下部のタイル壁とタイル床、等間隔の蛍光灯を描く。灯具の間は暗くなる。
- 「森林の小道」は「山道」に改め、土の道、起伏のある斜面、広葉樹と木漏れ日で構成した。「土手」は前後で左に川、右に林を置き、横向きでは川・土手道・林の順に並べた。
- 学校の廊下、商店街、住宅街の配色を参考画像に合わせた。ビル街は「配置密度」で追加される棟数を増やし、壁色にバリエーションを付けた。
- Win64 Debug / Release とも警告 0、エラー 0。10 景観の前後・左右、蛍光灯の間隔と明暗、川の位置、ビル街の密度を本番 AUF2 で検査した。54 枚が両構成で一致し、24 枚の前版比較画像も一致した。検査済みの Release を標準出力先へ配置した。
- 更新した 7 景観の見本は「Win64/Verification/v050/Release/WalkScene_UpdatedPresets.png」。

### 一本道・住宅街・商店街の配色（2026-12-03）

- 走行演出と配色をそろえた。「一本道」は青空、グレーのアスファルト、明るいコンクリートと、日向・日陰で色が異なる葉。「住宅街」は白や生成りの外壁、紺や茶の屋根、青みのある日陰。「商店街」は白灰色・赤茶の外壁、赤や深緑のひさし、石色の歩道。
- Debug / Release とも警告・エラー 0。54 枚の検査画像が両構成で一致した。住宅街と商店街を更新する前後では、その 2 景観に該当する 8 枚に差が出た。
- 一本道の比較画像は `Win64/Verification/RoadPalette`、住宅街と商店街の検査画像は `Win64/Verification/NeighborhoodPalettes/Release/Images` にある。

### トンネル（車用）の配色と照明（2026-12-03）

- 天井を暗くし、青みのあるグレーの路面と淡いコンクリートの腰壁を組み合わせた。前後移動では天井の両側に青白い灯具と暖色の灯具を配置し、天井面に淡い光を描く。横移動にも同じ壁材と灯色を使用する。
- Debug / Release とも警告・エラー 0。54 枚の検査画像が両構成で一致した。前版との差分は車用トンネルの 4 枚。検査済みの Release を標準出力先に配置した。検査画像は `Win64/Verification/VehicleTunnel/Release/Images` にある。

### 車用トンネルの壁面パネル（2026-12-03）

- パネルを腰壁より上に置き、枠、蓋、表示灯を壁と同じ面に描く。枠と蓋は壁色に近い明度にした。
- Debug / Release の描画検査を通過し、54 枚が一致した。検査済みの Release を標準出力先に配置した。検査画像は `Win64/Verification/InsetTunnelPanel/Release/Images` にある。
