# 著作権と共通基盤の由来

歩行演出（SYNC_WalkScene）  
Copyright (c) 2026 VRAMの魔術師

歩行演出のソースコード、付属の自作 Delphi 用 SDK、項目登録処理および配布用スクリプトは GNU General Public License v3.0（GPL-3.0-only）で提供します。全文は [LICENSE](LICENSE) を参照してください。

- **SYNC_WeatherFX** の共通基盤から、Delphi プロジェクト、DLL エントリーポイント、SDK の型定義、項目登録処理、ZIP 作成処理を継承しました。
- Delphi プロジェクトとビルド設定の継承元には **SYNC_AquaFX**、**SYNC_ParticleFX**、**SYNC_Mine**、**SYNC_Nicomea**、**SYNC_PhotoShot** が含まれます。項目登録処理の由来は **Syncroh2 / SYNC_Lyrics** です。
- 景観はプログラムで生成します。README の画像は歩行演出の出力を掲載したものです。

本体は Delphi RTL を使用します。配布 ZIP に同梱するファイルと対応するソースは、GitHub リリースの同じバージョンから取得できます。[ソースと配布物](https://github.com/vramwiz/SYNC_WalkScene/releases)
