# iOS через EAS

Обгортка, щоб підписати й залити Godot-збірку в TestFlight через Expo EAS
(ті самі Apple-креденшли, що й для інших застосунків акаунта `ch4r1y`).

CI (`.github/workflows/ios-testflight.yml`, запуск вручну; збірка на Mac-раннері GitHub, як у Shiftbook):
1. експортує Xcode-проєкт Godot у `ios-eas/ios/`;
2. кладе сюди `Podfile`, робить `pod install`;
3. `eas build -p ios --local` — підпис сертифікатами з EAS;
4. `eas submit -p ios` — завантаження в TestFlight.

Потрібен лише секрет репозиторію `EXPO_TOKEN`; підпис готує `scripts/prepare-signing.mjs`.
