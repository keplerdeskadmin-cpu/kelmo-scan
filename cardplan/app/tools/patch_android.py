"""Run after `flutter create .` in CI: permissions, receivers, name, icon, release signing."""
import pathlib, re, shutil
root = pathlib.Path(__file__).resolve().parent.parent
man = root / 'android/app/src/main/AndroidManifest.xml'
s = man.read_text()
perms = ['POST_NOTIFICATIONS', 'RECEIVE_BOOT_COMPLETED']
s = s.replace('<application', ''.join(f'    <uses-permission android:name="android.permission.{p}"/>\n' for p in perms) + '    <application', 1)
s = re.sub(r'android:label="[^"]*"', 'android:label="Card Planner"', s, count=1)
s = s.replace('</application>', '''        <receiver android:name=".ReminderReceiver" android:exported="false"/>
        <receiver android:name=".BootReceiver" android:exported="true">
            <intent-filter><action android:name="android.intent.action.BOOT_COMPLETED"/></intent-filter>
        </receiver>
    </application>''', 1)
man.write_text(s)

kt = root / 'android/app/src/main/kotlin/com/kepler/card_planner/MainActivity.kt'
kt.parent.mkdir(parents=True, exist_ok=True)
shutil.copy(root / 'android_src/MainActivity.kt', kt)

res = root / 'android/app/src/main/res'
for d in (root / 'android_res').iterdir():
    if d.is_dir():
        (res / d.name).mkdir(parents=True, exist_ok=True)
        for f in d.iterdir():
            shutil.copy(f, res / d.name / f.name)

g = root / 'android/app/build.gradle.kts'
t = g.read_text()
sign = '''    val ks = System.getenv("KELMO_KEYSTORE")
    signingConfigs {
        if (ks != null && file(ks).exists()) {
            create("kelmo") {
                storeFile = file(ks)
                storePassword = System.getenv("KELMO_KEYSTORE_PASS")
                keyAlias = "kelmo"
                keyPassword = System.getenv("KELMO_KEYSTORE_PASS")
            }
        }
    }

    buildTypes {'''
assert '    buildTypes {' in t, 'buildTypes not found'
t = t.replace('    buildTypes {', sign, 1)
t = t.replace('signingConfig = signingConfigs.getByName("debug")',
              'signingConfig = signingConfigs.findByName("kelmo") ?: signingConfigs.getByName("debug")', 1)
t += '\ndependencies {\n    implementation("androidx.core:core-ktx:1.13.1")\n}\n'
g.write_text(t)
print('patched'); print(man.read_text())
