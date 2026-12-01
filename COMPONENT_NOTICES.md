# ライセンスと共通基盤の由来

歩行演出（SYNC_WalkScene）  
Copyright (c) 2026 VRAMの魔術師

本体と自作の Delphi 用 SDK は GNU General Public License v3.0（GPL-3.0-only）です。全文は [LICENSE](LICENSE) を参照してください。

- **SYNC_WeatherFX** の Delphi プロジェクト設定、DLL エントリーポイント、Delphi 用 SDK、項目登録処理を継承しています。
- Delphi プロジェクトとビルド設定の継承元には **SYNC_AquaFX**、**SYNC_ParticleFX**、**SYNC_Mine**、**SYNC_Nicomea**、**SYNC_PhotoShot** が含まれます。項目登録処理の由来は **Syncroh2 / SYNC_Lyrics** です。
- `setup` には SYNC_WeatherFX の配布用ファイル一式を保持しています。

本体は Delphi RTL を使用します。景観はコードで生成します。
