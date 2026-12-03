# DOJO WALK permanent Android release signing

**Permanent signing is not yet enabled in the current GitHub Actions workflow.** The current CI APK uses the generated debug signing key, so a later APK may not install as an update over an earlier build. The steps below describe the key and secrets needed before the workflow is updated to use permanent signing.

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

Adding these secrets alone does not change the current workflow. The workflow must first be updated to decode the keystore, configure release signing properties and sign the APK with these secrets. Until that change is made and verified, treat CI APKs as test builds.
