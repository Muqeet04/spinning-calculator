# MM Spinning Calculator: code guide

A Flutter app for cotton spinning mills. One codebase ships as a website (Vercel) and an Android APK (GitHub Releases). It has ten calculators plus two planners, works fully offline, and has no backend, login or database. Everything you type is saved on the device.

## 1. What the app does

| Group | Screen | What it answers |
|---|---|---|
| Plan the mill | **New Mills Plan** | How many bags per day the blow room, cards and simplex machines must handle to feed a target ring-frame output. |
| Plan the mill | **Spin Plan (auto-balance)** | Starting from the ring frame, works backward through every department (winding, ring, simplex, drawing, comber, lap former, card, blow room) and balances the machine counts. |
| Produce | **Production Calculation** | Output per shift and per day for carding, draw frame, comber, simplex, ring frame and winding. |
| Produce | **Blow Room and Card Waste** | Waste percent, lap and sliver output, combined process loss. |
| Produce | **Ring Doff and Roving** | Doff time, roving packages used per day, shift and doff, from the yarn count. |
| Cost and check | **Profit and Loss** | Cotton blend table, spindle cost (making charges), per-count cost, profit or loss per day, month and year. |
| Cost and check | **Target Count Feasibility** | Screens a cotton lot against a target Ne count, with a practical count range and a trial recommendation. |
| Convert | **Count Conversion** | Ne, Nm, Tex, Denier, dtex, ktex, worsted, linen, woollen and grains per yard, plus length and weight to count. |
| Convert | **Pressure Conversion** | Bar, PSI, kg/cm2, kPa, mmHg, atm. |
| Convert | **Relative Humidity** | Dry and wet bulb reading to RH percent. |

Every calculator screen has the same header actions: **Save data** (keeps the inputs on this device), **Print** and **Save PDF** (a report of the inputs and results).

## 2. How the code is laid out

```
lib/
  main.dart                  Starts the app, loads saved inputs, mounts the router.
  app/
    router.dart              All 11 routes (go_router). Unknown routes go home.
    theme.dart               SpinColors (palette) and SpinLogicTheme (Material 3).
  core/
    saved_inputs.dart        Reads and writes each screen's inputs (shared_preferences).
    calc/                    Pure Dart maths. No Flutter imports. Fully unit tested.
      production.dart          Six machine output formulas.
      count_conversion.dart    Yarn count systems.
      pressure_conversion.dart
      humidity.dart            Psychrometer RH calculation.
      ring_doff.dart           Doff time and roving consumption.
      department_chain.dart    Shared department chain, enums and reference tables.
      new_mills_plan.dart      New Mills Plan calculation.
      spin_plan.dart           Spin Plan calculation.
  ui/
    screens/                 One file per route (home plus the 11 modules).
    widgets/                 Shared pieces (see section 4).
test/                        126 tests (calculations, screens, saving, PDFs, layout).
web/                         Web shell, manifest, favicon and icons.
android/                     Android project (Gradle, launcher icons, signing).
assets/                      Logo and data files.
scripts/build-web.sh         Builds the website for Vercel.
.github/workflows/           CI: tests, APK build, release publish.
plan.md                      The original build brief and the reference formulas.
audit/                       Audit reports and failing tests for known bugs.
```

The rule that holds the project together: **maths lives in `lib/core/calc/`, screens only collect input and show results.** Two exceptions: the blow room, profit and loss, and target feasibility maths still live inside their screen files, so they are harder to test.

## 3. How a screen works

1. The screen reads its saved inputs with `SavedInputs.read(key)` when it opens.
2. Each text field is a `StyledTextField` with an initial value. Typing updates a variable with `setState`.
3. On every change the screen calls the calculator in `core/calc/` and shows the numbers in `ResultTile`s. There is no Calculate button.
4. The screen is wrapped in `PageScaffold`, passing a `saveKey` and an `inputsToSave` function. That gives the header, the **Save data** button and the PDF actions.

## 4. Shared widgets (`lib/ui/widgets/`)

- `page_scaffold.dart`: header (light, with the logo), page body, Save data, Print, Save PDF, and the Android back-button handling.
- `input_card.dart`: white section card with a title.
- `result_tile.dart`: one labelled result value, with an orange highlight option.
- `styled_text_field.dart`, `styled_dropdown.dart`: the input styles.
- `responsive_layout.dart`: switches between stacked (phone) and side-by-side (wide) layouts.
- `pdf_report_helpers.dart`: building blocks for the PDF reports.

## 5. Saving and reports

- **Save data** stores a map of the screen's inputs under its key (for example `spin_plan`) in `shared_preferences`. On the web this is browser local storage. The success message appears only if the write worked.
- **Print** and **Save PDF** build a report with the `pdf` and `printing` packages from the same inputs and results.

## 6. The planners

`department_chain.dart` defines the departments and the machine formulas, taking working hours as an input. `new_mills_plan.dart` and `spin_plan.dart` call those formulas in order, so each department's required output becomes the next one's input. The reference tables there (twist multipliers, spindle speeds, OPS) are **placeholders**. Replace them with your own mill's numbers before relying on the plans.

## 7. Build, test, release

| Task | Command |
|---|---|
| Run tests | `flutter test` |
| Check code | `flutter analyze` |
| Build website | `flutter build web --release` (Vercel runs `scripts/build-web.sh`) |
| Build APK | `flutter build apk --release` |

- **CI** (`.github/workflows/build-android.yml`): runs tests, builds the APK, uploads it, and on `main` publishes it over release `v1.0.1`.
- **Website:** every push to `main` redeploys on Vercel.
- **Signing:** the release APK is signed with the debug key until the signing key and secrets are set up (that work is on a separate branch).

## 8. Known gaps

The full list is in `audit/`. The main open ones:
- Costing and blow-room inputs are not validated.
- Target feasibility ignores fibre length.
- Ring doff can give impossible values.
- Profit and Loss header fields fall back to silent defaults when left empty.
- Some controls have no accessible labels, and numeric fields use a text keyboard.
- On phones, results can sit below many input fields.
