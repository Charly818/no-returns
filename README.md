# Поверненню не підлягає (прототип)

Хорор-пригода про антикварну крамницю в туманному містечку. Godot 4.7, рендерер Compatibility.
Дизайн і сюжет: [docs/DESIGN.md](docs/DESIGN.md).

## Запуск

Відкрити папку в Godot 4.7 і натиснути Play. Або з консолі:

```
godot --path .
```

Керування: WASD/стрілки — рух, E/пробіл — дія, R (утримувати) — завести скриньку.
У крамниці від першої особи: WASD — хода зі стрейфом, миша (клік — захопити, Esc — відпустити) або ←/→ — огляд,
на геймпаді — правий стік.
На телефоні: стік зліва, кнопки ДІЯ та ЗАВЕСТИ справа. Геймпад теж працює.

## Звуки

Усі звуки генеруються кодом: `python3 tools/gen_audio.py` (потрібен numpy).

## Перевірка

Юніт-тести керування й огляду (headless, код виходу 1 при провалі; ганяються і в CI):

```
godot --headless --path . --script res://tools/tests.gd
```

Автопілот проходить ніч сам і зберігає скріншоти:

```
godot --path . -- test=full shots=/tmp/shots speed=6 choice=0
```

`choice=1` обирає другі варіанти відповідей (скринька лишається мовчати).
`start=memory` одразу кидає у спогад.

## Веб-збірка

```
godot --headless --path . --export-release Web build/web/index.html
python3 tools/pack_web.py build/web build/pub "Поверненню не підлягає"
```

`pack_web.py` ділить рушій на частини до 20 МБ і додає власний завантажувач.

## Мобільні збірки

Пресети в `export_presets.cfg`: **Android** (arm64-v8a, GL Compatibility, альбомна орієнтація,
без gradle) та **iOS** (лише Xcode-проєкт, без підпису). Ключів і сертифікатів у репозиторії
немає — підпис тільки через змінні середовища / секрети GitHub.

### CI

`.github/workflows/build.yml` на кожен push у `main`/`mobile-builds` і на PR збирає:

| Job | Runner | Артефакт |
|---|---|---|
| Web | ubuntu | `web` — готова до викладання папка (`pack_web.py`) |
| Android | ubuntu | `android` — debug APK (debug keystore генерується в CI) |
| iOS | macos | `ios-xcode-project` — непідписаний Xcode-проєкт (+ пробна компіляція без підпису) |

Godot і потрібні шаблони ставить `tools/ci_install_godot.sh` (кешується між запусками).

### Android локально

Потрібні Godot 4.7.1 + шаблони, JDK 17+ і Android SDK з `platform-tools` та `build-tools`
(Godot шукає SDK за шляхом з Editor Settings, за замовчуванням `~/Android/Sdk`).

```
tools/ci_install_godot.sh 'android_*'
keytool -genkeypair -keystore /tmp/debug.keystore -storepass android -alias androiddebugkey \
  -keypass android -keyalg RSA -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH=/tmp/debug.keystore
export GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
godot --headless --path . --export-debug Android build/android/no-returns.apk
adb install -r build/android/no-returns.apk
```

`package/unique_name` зараз плейсхолдер `com.example.noreturns` — перед публікацією
замініть на свій (і в iOS `application/bundle_identifier`).

### iOS локально

Xcode-проєкт експортується навіть на Linux, але зібрати й підписати `.ipa` можна лише на macOS:

```
tools/ci_install_godot.sh 'ios.zip'
godot --headless --path . --export-release iOS build/ios/NoReturns.xcodeproj
open build/ios/NoReturns.xcodeproj   # у Xcode: Signing & Capabilities → свій Team
```

### TestFlight без свого Mac (як Shiftbook)

Збірка йде на Mac-раннері GitHub Actions (`eas build --local`), а не на серверах Expo, тож
безкоштовні iOS-білди Expo не витрачаються. Android цей workflow не чіпає.

- Підпис: `ios-eas/scripts/prepare-signing.mjs` бере з акаунта Expo `ch4r1y` наявні
  Apple Distribution certificate і App Store Connect API key (ті самі, що для VeltroUp/Shiftbook),
  через API Apple реєструє Bundle ID `com.ch4r1y.noreturns` і створює (або перевикористовує)
  App Store provisioning profile; EAS збирає з `credentialsSource: local`. На час збірки ці ключі
  лежать на раннері GitHub (замасковані в лозі, видаляються після запуску).
- Завантаження в TestFlight: `xcrun altool` з тим самим API key.

1. expo.dev → Account Settings → Access Tokens → Create token (акаунт `ch4r1y`).
2. GitHub → цей репозиторій → Settings → Secrets and variables → Actions → New secret:
   `EXPO_TOKEN` = токен із п. 1.
3. Разово: App Store Connect → Apps → «+» → New App, Bundle ID `com.ch4r1y.noreturns`
   (якщо його ще нема, workflow зупиниться на першому кроці з цією підказкою).
4. Actions → **No Returns iOS build to TestFlight** → Run workflow (`.github/workflows/ios-testflight.yml`).

### Секрети для підпису (Settings → Secrets and variables → Actions)

Додавайте лише в налаштуваннях репозиторію, не в код і не в чат.

Android release (необов'язково; якщо задано — CI додатково збирає release APK):

- `ANDROID_KEYSTORE_BASE64` — upload/release keystore, `base64 -w0 release.keystore`
- `ANDROID_KEYSTORE_ALIAS` — alias ключа
- `ANDROID_KEYSTORE_PASSWORD` — пароль

iOS: лише `EXPO_TOKEN` (див. «TestFlight без Mac» вище).
