# markdowner

[한국어](README.md) · [简体中文](README.zh-CN.md) · **日本語**

macOS 14 以降で動作する、オフラインの Markdown エディタです。ライブプレビュー、LaTeX 数式、PDF 書き出しに対応しています。

## インストール

[GitHub Releases](https://github.com/jinhuyk/markdowner/releases/latest) から DMG をダウンロードし、**markdowner.app** を **アプリケーション**フォルダにドラッグします。Apple シリコン搭載 Mac と Intel 搭載 Mac に対応しています。

配布用 DMG は Apple の公証を受けていないため、初回起動時に macOS によってブロックされる場合があります。[Apple のアプリを開く方法](https://support.apple.com/ja-jp/102445)

アプリメニューの **Check for Updates…** で新版を確認できます。**Install and Relaunch** を選ぶと、Sparkle が署名を検証し、更新をインストールしてアプリを再起動します。

## 使い方

- ツールバーの **Edit**、**Split**、**Preview** で編集・左右分割・プレビューを切り替え、表示倍率を調整できます。左右分割では中央の境界線をドラッグして幅を変えられます。
- **Outline** の見出しをクリックすると、対応する原文へ移動します。プレビューで段落や数式をクリックして、対応する Markdown を選択することもできます。
- **Insert** から H1〜H6 の見出し、表、リスト、引用、コードブロック、リンク、区切り線、数式を挿入できます。**Table** では列数と本文の行数を選べます。表内では Tab と Shift-Tab でセル間を移動できます。
- テキストを選択すると、フローティングメニューから見出し、太字、斜体、リンク、取り消し線、インラインコードなどを適用できます。
- ウインドウの書類名からファイル名を変更できます。**Export PDF** では書式と LaTeX 数式を含む PDF を保存します。
- ⌘O で開き、⌘S で保存します。エディタでは ⌘B で太字、⌘I で斜体、⌘K でリンクを挿入します。

## LaTeX 数式

インライン数式は `$...$` または `\(...\)`、独立した数式は `$$...$$` または `\[...\]` で囲みます。MathJax が AMS 環境、行列、ユーザー定義マクロなどをオフラインで描画します。コードブロックとインラインコードは原文のまま表示します。

## ビルド

    ./build-app.sh
    open ".build/markdowner.app"

`./package-dmg.sh` でユニバーサル DMG と SHA-256 チェックサムを生成できます。macOS 26 以降の SDK を含む Xcode Command Line Tools または Xcode が必要です。

## ライセンス

markdowner のソースコードは [MIT](LICENSE) ライセンスです。同梱の markdown-it 14.2.0 と MathJax 3.2.2 には、それぞれの[ライセンス](Sources/MDView/Resources/Preview)が適用されます。
Sparkle 更新フレームワークとその[ライセンス](Assets/Sparkle.LICENSE)も同梱しています。
