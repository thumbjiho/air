# 업데이트 출시 순서

새 버전을 App Store에 낼 때마다 이 순서를 따른다.

## 1. 번호 올리기

번호는 프로젝트 수준 빌드 설정에 있어서 앱과 위젯(AirchiveWidgets)이 함께 따라간다. 타깃마다 따로 바꾸지 않는다.

- **빌드 번호** (`CURRENT_PROJECT_VERSION`): 업로드할 때마다 무조건 1씩 올린다. 같은 버전을 다시 올릴 때도 올린다. 같은 번호는 업로드가 거절된다.
- **버전** (`MARKETING_VERSION`): 새 버전을 낼 때만 바꾼다.
  - 버그 수정: 1.0 → 1.0.1
  - 새 기능: 1.0 → 1.1

`Airchive.xcodeproj/project.pbxproj`에 Debug와 Release 두 줄씩 있다. Xcode에서는 프로젝트 → Build Settings에서 바꾼다.

## 2. 출시 전 점검

시뮬레이터에서 아래 흐름을 한 번씩 확인한다.

- **티켓**: 새 티켓 발권, 편집 열기·닫기, 삭제, 격자 ↔ 한 장씩 보기, 이미지 저장
- **비행**: 체크인 → 절취선 뜯기 → 비행 → 도착 → 보관하기. 1분짜리 테스트 비행(LAS→HKG)으로 하면 빠르다.
- **보관한 티켓**: 사진 추가·바꾸기·없애기, 원상복구(사진도 함께 빠지는지)
- **화면 상태**: 기내 조명 끄기, 다크 모드

실기기에서 확인한다.

- 잠금 화면과 다이내믹 아일랜드의 라이브 액티비티
- 발권구 위치

TestFlight로 설치하면 편하다.

## 3. 커밋과 아카이브

1. 변경 사항을 커밋한다. `xcuserdata/`, `project.xcworkspace/`, `ios/build/`는 넣지 않는다.
2. Xcode에서 실행 대상을 **Any iOS Device**로 고르고 **Product → Archive**를 누른다.
   - 터미널에서 할 때:
     ```bash
     xcodebuild -project Airchive.xcodeproj -scheme Airchive -configuration Release \
       -destination 'generic/platform=iOS' -allowProvisioningUpdates archive \
       -archivePath ~/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)/"Airchive <버전> (<빌드>).xcarchive"
     ```
3. **Window → Organizer → Archives**에서 방금 만든 아카이브를 고른다. **Distribute App → App Store Connect → Upload**로 올린다. 서명은 자동 관리를 쓴다.

## 4. App Store Connect

1. 왼쪽 'iOS 앱' 옆 **＋**로 새 버전 번호를 만든다.
2. **이 버전의 새로운 기능**을 쓴다. 사용자가 보는 업데이트 설명이다.
3. 화면이 눈에 띄게 바뀌었으면 스크린샷을 새로 찍는다. 원본과 제출 문구는 `store/`에 있다.
4. 처리가 끝난 빌드를 **빌드** 칸에서 고른다. 업로드 후 수십 분 걸리고, 끝나면 메일이 온다.
5. **앱 규정 준수**와 **앱이 수집하는 개인정보**가 지금도 맞는지 확인한다. 새 기능이 데이터를 쓰면 고친다.
6. **앱 심사 정보 → 메모**에 헷갈릴 만한 조작법을 적는다. 예: 절취선을 끝에서 끝까지 그어야 비행이 시작된다.
7. **출시 방식**을 고른다. 수동으로 두면 승인 뒤 원하는 때에 내보낼 수 있다.
8. **심사에 추가 → 제출**한다.

## 5. 거절되면

1. 해결 센터에서 거절 사유(가이드라인 번호)를 확인한다.
2. 고치고, **빌드 번호를 올려** 다시 아카이브하고 업로드한다.
3. 해결 센터에 답변을 남긴다. 심사 메모에도 짧게 적는다.
4. 다시 제출한다.

제출을 취소하면 버전 상태가 '개발자가 취소함'이 되고, 빌드를 바꿔 다시 제출할 수 있다.

## 6. 출시되면

출시된 커밋에 태그를 단다.

```bash
git tag ios-v<버전> && git push origin ios-v<버전>
```

`ios-native` 브랜치를 `main`에 합치고 푸시한다.
