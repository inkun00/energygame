# 숲 로비와 게임 그래픽 마무리

**목표**   4d55ef0의 조작, 점수, 시간, 보상, 통신을 유지하면서 숲 시안과 부품 시안을 반영한다. 기준은 [디자인 지침](../../design-polish-implementation.md)과 사용자가 확정한 A안이다.

**구조**   Godot의 기존 Control, 3D 메시, 셰이더만 사용한다. 장식은 포커스나 클릭을 받지 않으며 게임 난수를 사용하지 않는다.

## 확인 순서

- [x] LobbyUI.tscn, LobbyUI.gd, LobbyBackgroundFX.gd에서 전신과 버튼 겹침을 없앤다. LobbyPortraitLayoutTest와 가로 화면에서 캐릭터 교체 및 복귀를 확인한다.
- [x] CommercialUI.gd의 버튼과 그림 배경을 LearningVillageUI.gd, MaterialInfo.gd, AdventurePlanner.gd에 적용한다. QuizParticipationTest와 LearningVillageUITest, 브라우저에서 재료 설명 열기 및 닫기, 카드 재선택을 확인한다.
- [x] TileMarker3D.gd, PlayerPawn.gd의 테두리, 그림자, 이름 바탕을 정리하고 마을에 새로 세운 시설에만 빛을 표시한다. BoardReadabilityTest 및 건설 화면에서 칸 번호와 중복 연출을 확인한다.
- [x] ArcadeHorizon.gd의 9종 배경, HydroGateRun3D.gd의 상태판, hydraulic_water.gdshader의 반사를 다듬는다. HydroCurrentTest, MiniGameVisualStyleTest와 각 게임 플레이 화면에서 판독성과 시간, 입력을 확인한다.
- [x] CI 목록 전체와 별도 퀴즈 테스트를 실행하고 Web으로 내보낸다. 로컬 브라우저에서 조작한 빌드를 게시 대상으로 확정한다.

## 검증 결과

- 1280×720 숲 로비에서 캐릭터 9명의 기술 설명이 들어가며, 390×844 세로 화면에서 선택 후 원래 화면으로 돌아온다.
- 1024×600, 1280×720에서 세 장의 부품 카드가 보인다. 웹 튜토리얼에서 가방 → 수력 터빈 설명 → 가방 복귀 → 목표 선택 → 퀴즈 → 부품 설명 → 닫기 → 선택을 실행했다.
- 100칸 보드의 경로와 이름표를 확인했다. 시설 두 곳 배치 0.51초 뒤 빛 두 개가 나타났고 1.14초 뒤 남은 효과는 없었다.
- 브라우저에서 태양광, 풍력, 스마트 시티, 대기전력, 수력, 에너지 분류, 배터리, 통학 버스, 열 손실 9종의 시작과 키보드 입력을 확인했다. 수력의 세 수문은 개발용 장면으로 따로 열어 확인했다.
- CI 49개와 QuizParticipationTest가 통과했다. 연습 복귀 시 수력 카메라 위치 차이를 발견해 초기 위치를 맞췄다. 이후 관련 검사 8개와 수력 브라우저 연습·복귀·플레이 검사를 다시 통과했다. 1280×720 안내 화면 차이는 0.67%였다.
- 배포 후에는 원격 커밋과 운영 파일 해시, 첫 화면과 튜토리얼을 대조한다.
