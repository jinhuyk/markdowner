# markdowner

**한국어** · [简体中文](README.zh-CN.md) · [日本語](README.ja.md)

macOS 14 이상에서 실행되는 오프라인 Markdown 편집기입니다.

## 설치

[GitHub Releases](https://github.com/jinhuyk/markdowner/releases/latest)에서 DMG를 다운로드해 열고 **markdowner.app**을 **Applications**로 드래그합니다. Apple Silicon과 Intel Mac을 지원합니다.

배포용 DMG에는 Apple 공증이 적용되어 있지 않습니다. 첫 실행에서 macOS가 앱을 차단할 수 있습니다. [Apple의 macOS 앱 열기 안내](https://support.apple.com/ko-kr/102445)

앱 메뉴의 **Check for Updates…**에서 새 버전을 확인할 수 있습니다. **Install and Relaunch**를 선택하면 Sparkle이 서명된 업데이트를 검증하고 설치한 뒤 앱을 다시 엽니다.

## 사용

- 상단 도구 막대에서 Edit, Split, Preview를 전환하고 배율을 조절합니다. Outline에서 문서 제목을 클릭하면 해당 원문 줄로 이동합니다. 나란히 보기에서는 가운데 구분선을 드래그해 너비를 바꿀 수 있습니다.
- Insert 메뉴에서 H1–H6 제목, 표, 목록, 인용문, 코드, 링크, 구분선 또는 수식을 삽입합니다. Table을 고르면 열과 본문 행 수를 선택할 수 있습니다. 표 안에서는 Tab과 Shift-Tab으로 셀 사이를 이동할 수 있습니다.
- 창의 문서 제목에서 이름을 바꾸고, Export PDF 버튼으로 서식과 LaTeX 수식을 포함한 PDF를 저장합니다.
- 미리보기의 문단이나 수식을 클릭하면 왼쪽 편집기가 해당 원문으로 이동하고 선택합니다.
- 텍스트를 선택하면 선택 영역 아래에 반투명 서식 메뉴가 나타납니다. 본문, H1–H6 제목, 굵게, 기울임, 링크를 적용할 수 있습니다. 추가 서식 메뉴에는 취소선, 인라인 코드, 인용문, 글머리표 목록, 번호 목록, 체크리스트, 코드 블록이 있습니다.
- ⌘O로 열고 ⌘S로 저장합니다. 편집기에서 ⌘B로 굵게, ⌘I로 기울임, ⌘K로 링크를 삽입합니다.

## LaTeX 수식

인라인은 달러 기호 한 쌍 또는 백슬래시 소괄호, 블록은 달러 기호 두 개씩 또는 백슬래시 대괄호로 감쌉니다. AMS 환경, 행렬, 사용자 정의 매크로 등 MathJax가 구현한 TeX 수식을 오프라인으로 렌더링합니다. 코드 블록과 인라인 코드는 원문 그대로 표시합니다.

## 빌드

    ./build-app.sh
    open ".build/markdowner.app"

두 아키텍처용 DMG와 SHA-256 파일은 `./package-dmg.sh`로 만들 수 있습니다. 빌드 도구는 macOS 26 이상 SDK를 포함한 Xcode Command Line Tools 또는 Xcode가 필요합니다.

## 업데이트 배포

`./package-dmg.sh`로 빌드한 앱을 `ditto -c -k --keepParent .build/markdowner.app markdowner-update.zip`으로 압축한 뒤, ZIP과 릴리스 노트를 빈 디렉터리에 둡니다. Sparkle의 `generate_appcast --account jinhuyk.markdowner --download-url-prefix https://github.com/jinhuyk/markdowner/releases/download/v<버전>/ --embed-release-notes <디렉터리>`로 서명된 배포 목록을 생성합니다. GitHub 릴리스에 DMG와 자동 업데이트용 ZIP을 올린 뒤 생성된 `appcast.xml`을 저장소 루트에 반영합니다. 서명에 필요한 개인 키는 빌드 Mac의 키체인에 있습니다.

## 라이선스

markdowner 소스 코드는 [MIT](LICENSE)입니다. 앱에 포함된 markdown-it 14.2.0과 MathJax 3.2.2는 각자의 [라이선스](Sources/MDView/Resources/Preview)를 따릅니다.
Sparkle 업데이트 프레임워크의 [라이선스](Assets/Sparkle.LICENSE)도 포함되어 있습니다.
