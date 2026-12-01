# DOJO WALK permanent Android release signing

The release workflow now requires a permanent signing key. This prevents a later APK from being signed with a different temporary CI key and rejected as an update by Android.

## Create the key once

On a trusted computer or Android device with Java `keytool` and GNU `base64` installed, run:

```sh
keytool -genkeypair -v -keystore dojo-walk-release.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias dojowalk
base64 -w 0 dojo-walk-release.jks
```

Choose a strong keystore password when prompted. Use the same value for the key password if you want simpler secret management. Keep the generated JKS file and both passwords in a secure offline backup. Losing the key means Android will not allow future APK updates over installations signed with it.

## Add GitHub Actions secrets

In the repository, open **Settings → Secrets and variables → Actions → New repository secret** and add:

- `ANDROID_KEYSTORE_BASE64`: the complete single-line output from the base64 command
- `ANDROID_STORE_PASSWORD`: the keystore password
- `ANDROID_KEY_ALIAS`: `dojowalk`
- `ANDROID_KEY_PASSWORD`: the key password

Never commit or upload the JKS file or expose these values in issues, chat, source code, or workflow logs.

After all four secrets are configured, manually run **Build DOJO WALK APK** from the Actions tab. The workflow will fail early with a clear message if any secret is missing. The APK is signed with the same permanent key on every subsequent release.
