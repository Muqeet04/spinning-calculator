# MM Spinning Calculator (Spin Logic)

An offline Android app for spinning-mill engineers and managers to plan, balance and cost a mill: yarn count conversions, production targets, doffing schedules, waste and profit/loss, all in one place.

📱 **Download:** [latest APK release](https://github.com/Muqeet04/spinning-calculator/releases/latest) · 📘 [User guide (PDF)](Spin_Logic_User_Guide.pdf)

## Features
- **Count conversion** between yarn count systems
- **Pressure conversion** and **humidity** calculators
- **Ring doff** timing from reference data
- **Production** and **target feasibility** planning
- **Blow room waste** tracking
- **Profit & loss** and **new mill planning**
- **Spin plan** builder
- PDF report export, works fully offline

## Tech Stack
Flutter · Dart · Riverpod · go_router · shared_preferences · pdf/printing · GitHub Actions (automated APK builds and releases)

## How to Run
```bash
git clone https://github.com/Muqeet04/spinning-calculator.git
cd spinning-calculator
flutter pub get
flutter run            # on a connected device or emulator
flutter test           # unit and layout tests
flutter build apk --release
```

Every push to `main` runs the tests and publishes a fresh APK to Releases via `.github/workflows/build-android.yml`.

## Project Structure
```
lib/
├── app/          # router and theme
├── core/calc/    # pure calculation logic (unit tested)
└── ui/screens/   # one screen per calculator
assets/data/      # reference tables (count potential, production, ring doff)
test/             # calculation and layout tests
```
