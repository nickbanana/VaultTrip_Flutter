# PROJECT: Vault Trip

## about this project

This project convert your [Obsidian](https://obsidian.md/) vault into a mobile-friendly trip planner. Mainly for my own use, currently only support Android.

## language

This project is written in Dart, and the UI is built with Flutter Material 3.

## main dependencies

Riverpod

## formatting

Run `dart format lib test` before committing. CI fails if any file is not formatted (`--set-exit-if-changed`).

## 實機驗證

雲端開發環境沒有 Android 可建置或測試。只在測試裡（含模擬手勢）驗證過、沒在實機試過的功能，要把驗證項目加進 `docs/device-verification.md`，並在回報時說明沒有實機驗證。

## sample trip

`docs/sample-trip/` 是展示 app **所有功能**的範例旅途資料夾（行程、景點清單、候選行程、`schema.yml`），功能對照見 `docs/sample-trip.md`。

**新增新功能，或調整 `schema.yml`（包含內建的 `assets/schemas/trip_schema_v1.yml`）之後，也要把這份範例做修改**：讓範例用到新功能、讓 `docs/sample-trip/schema.yml` 和內建 schema 一致、更新 `docs/sample-trip.md` 的功能對照表，並在 `test/sample_trip_test.dart` 加上檢查，確認測試通過。
