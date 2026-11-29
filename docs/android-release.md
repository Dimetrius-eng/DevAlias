# Android release signing

1. Copy `android/key.properties.example` to `android/key.properties`.
2. Create a private keystore outside Git:

```powershell
keytool -genkeypair -v -keystore android\keys\devalias-release.jks -alias devalias -keyalg RSA -keysize 2048 -validity 10000
```

3. Put the chosen passwords and alias in `android/key.properties`.

Never commit the `.jks` file or `key.properties`. Losing this keystore prevents publishing updates under the same Google Play application identity.
