# はと先生の将棋教室

将棋の初心者・初級者向け学習アプリ（iPhone / iPad、iOS 18以降、SwiftUI）。

- `ShogiDojo.xcodeproj` … Xcodeで開いて実行
- `ShogiDojo/` … 画面
- `ShogiCore/` … ルール、AI、詰将棋ソルバー、教材（`Curriculum.swift`、`TsumeBook.swift`）

教材を直したら `cd ShogiCore && swift test --parallel` を実行してください。手順の反則、教える手の大きな損、詰将棋の余詰を検出します。

正式名称: はと先生の将棋教室 / Bundle ID・SKU: `tokyo.hatonosu.shogidojo`
