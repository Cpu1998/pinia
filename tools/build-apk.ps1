param([string]$SdkRoot = (Join-Path $env:LOCALAPPDATA 'Android\sdk'))
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$buildTools = Join-Path $SdkRoot 'build-tools\36.0.0'
$androidJar = Join-Path $SdkRoot 'platforms\android-36\android.jar'
$outputRoot = Join-Path $projectRoot 'app\build\manual'
$resourceZip = Join-Path $outputRoot 'compiled-resources.zip'
$apk = Join-Path $outputRoot 'piano-unsigned.apk'
$generatedJava = Join-Path $outputRoot 'generated'
$classDirectory = Join-Path $outputRoot 'classes'
$classesJar = Join-Path $outputRoot 'classes.jar'
$dexDirectory = Join-Path $outputRoot 'dex'
$alignedApk = Join-Path $outputRoot 'piano-aligned.apk'
$unsignedApk = Join-Path $outputRoot 'piano-unsigned.apk'
$finalApk = Join-Path $projectRoot 'app\build\outputs\apk\debug\piano-room-debug.apk'
$keyStore = Join-Path $env:USERPROFILE '.android\debug.keystore'
$keyStorePassword = 'android'
$keyPassword = 'android'
$keyAlias = 'androiddebugkey'
$javaHome = Join-Path $env:ProgramFiles 'Microsoft\jdk-21.0.12.101-hotspot'
if (-not (Test-Path (Join-Path $javaHome 'bin\javac.exe'))) { $javaHome = Join-Path $env:ProgramFiles 'Android\Android Studio\jbr' }
if (-not (Test-Path (Join-Path $buildTools 'aapt2.exe'))) { throw "Android SDK build tools 36.0.0 not found under $SdkRoot" }
if (-not (Test-Path $keyStore)) {
    $keyStoreDirectory = Split-Path $keyStore -Parent
    New-Item -ItemType Directory -Force $keyStoreDirectory | Out-Null
    $keyTool = Join-Path $javaHome 'bin\keytool.exe'
    & $keyTool -genkeypair -v -keystore $keyStore -storepass $keyStorePassword `
        -keypass $keyPassword -alias $keyAlias -keyalg RSA -keysize 2048 -validity 10000 `
        -dname 'CN=Android Debug,O=Android,C=US'
    if ($LASTEXITCODE -ne 0) { throw 'Debug keystore generation failed' }
}
$env:JAVA_HOME = $javaHome
New-Item -ItemType Directory -Force $outputRoot, $generatedJava, $classDirectory, $dexDirectory, (Split-Path $finalApk -Parent) | Out-Null
Remove-Item -LiteralPath $generatedJava, $classDirectory, $dexDirectory -Recurse -Force
New-Item -ItemType Directory -Force $generatedJava, $classDirectory, $dexDirectory | Out-Null
$aapt = Join-Path $buildTools 'aapt2.exe'
& $aapt compile --dir (Join-Path $projectRoot 'app\src\main\res') -o $resourceZip
if ($LASTEXITCODE -ne 0) { throw 'Android resource compilation failed' }
$linkArgs = @('link', '-o', $apk, '--manifest', (Join-Path $projectRoot 'app\src\main\AndroidManifest.xml'), '-I', $androidJar, '--java', $generatedJava, '--min-sdk-version', '23', '--target-sdk-version', '35', '--version-code', '2', '--version-name', '1.0.1', '--debug-mode', '-A', (Join-Path $projectRoot 'app\src\main\assets'), '-0', 'wav', $resourceZip)
& $aapt @linkArgs
if ($LASTEXITCODE -ne 0) { throw 'Android resource linking failed' }
$sourceFiles = @(Get-ChildItem (Join-Path $projectRoot 'app\src\main\java') -Filter '*.java' -Recurse -File; Get-ChildItem $generatedJava -Filter '*.java' -Recurse -File)
$javacArgs = @('-source', '8', '-target', '8', '-encoding', 'UTF-8', '-classpath', $androidJar, '-d', $classDirectory) + @($sourceFiles.FullName)
& (Join-Path $javaHome 'bin\javac.exe') @javacArgs
if ($LASTEXITCODE -ne 0) { throw 'Android Java compilation failed' }
& (Join-Path $javaHome 'bin\jar.exe') cf $classesJar -C $classDirectory .
if ($LASTEXITCODE -ne 0) { throw 'Java classes packaging failed' }
& (Join-Path $buildTools 'd8.bat') --min-api 23 --lib $androidJar --output $dexDirectory $classesJar
if ($LASTEXITCODE -ne 0) { throw 'Android DEX compilation failed' }
if ($apk -ne $unsignedApk) { Copy-Item -LiteralPath $apk -Destination $unsignedApk -Force }
& (Join-Path $javaHome 'bin\jar.exe') uf $unsignedApk -C $dexDirectory classes.dex
if ($LASTEXITCODE -ne 0) { throw 'DEX insertion failed' }
& (Join-Path $buildTools 'zipalign.exe') -f -p 4 $unsignedApk $alignedApk
if ($LASTEXITCODE -ne 0) { throw 'APK alignment failed' }
& (Join-Path $buildTools 'apksigner.bat') sign --ks $keyStore --ks-pass ('pass:' + $keyStorePassword) --key-pass ('pass:' + $keyPassword) --ks-key-alias $keyAlias --out $finalApk $alignedApk
if ($LASTEXITCODE -ne 0) { throw 'APK signing failed' }
& (Join-Path $buildTools 'apksigner.bat') verify --verbose $finalApk
if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed' }
Write-Output "APK created: $finalApk"
