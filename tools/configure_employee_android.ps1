# From existing Flutter project root. Native scaffold stays local.
# Run without -EnableFirebase for foreground Android alerts.
# Run with -EnableFirebase only after the matching google-services.json has been downloaded.
param([switch]$EnableFirebase)
$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$manifest = Join-Path $root 'android\app\src\main\AndroidManifest.xml'
if (!(Test-Path $manifest)) { throw 'AndroidManifest.xml not found. Run from your existing Flutter project.' }
$appKts = Join-Path $root 'android\app\build.gradle.kts'
$appGroovy = Join-Path $root 'android\app\build.gradle'
$kts = Test-Path $appKts
$app = if ($kts) { $appKts } else { $appGroovy }
if (!(Test-Path $app)) { throw 'Android app Gradle file not found.' }
$gradle = Get-Content $app -Raw
if ($gradle -notmatch '(?m)^\s*android\s*\{') { throw 'Inspect Android Gradle android block before setup.' }
# Enable Java API compatibility required by flutter_local_notifications 21.
# Existing Java/JDK and applicationId remain unchanged.
$desugarFlag = if ($kts) { 'isCoreLibraryDesugaringEnabled = true' } else { 'coreLibraryDesugaringEnabled true' }
if ($gradle -match '(?m)^\s*(isCoreLibraryDesugaringEnabled|coreLibraryDesugaringEnabled)\s*(=\s*)?false\b') {
    $gradle = [regex]::Replace($gradle,'(?m)^(\s*(?:isCoreLibraryDesugaringEnabled|coreLibraryDesugaringEnabled)\s*(?:=\s*)?)false\b','$1true')
} elseif ($gradle -notmatch '(?m)^\s*(?:isCoreLibraryDesugaringEnabled|coreLibraryDesugaringEnabled)\s*(?:=\s*)?true\b') {
    if ($gradle -match '(?m)^\s*compileOptions\s*\{') {
        $gradle = ([regex]'(?m)^(\s*compileOptions\s*\{)').Replace($gradle, ('$1'+[Environment]::NewLine+'        '+$desugarFlag), 1)
    } else {
        $gradle = ([regex]'(?m)^(\s*android\s*\{)').Replace($gradle, ('$1'+[Environment]::NewLine+'    compileOptions {'+[Environment]::NewLine+'        '+$desugarFlag+[Environment]::NewLine+'    }'),1)
    }
}
$dep = if ($kts) { 'coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")' } else { "coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'" }
if ($gradle -match 'com\.android\.tools:desugar_jdk_libs:(\d+\.\d+\.\d+)') {
    if ([version]$Matches[1] -lt [version]'2.1.4') { $gradle = [regex]::Replace($gradle,'com\.android\.tools:desugar_jdk_libs:\d+\.\d+\.\d+','com.android.tools:desugar_jdk_libs:2.1.4') }
} elseif ($gradle -match '(?m)^\s*dependencies\s*\{') {
    $gradle = ([regex]'(?m)^(\s*dependencies\s*\{)').Replace($gradle, ('$1'+[Environment]::NewLine+'    '+$dep),1)
} else {
    $gradle += [Environment]::NewLine+'dependencies {'+[Environment]::NewLine+'    '+$dep+[Environment]::NewLine+'}'+[Environment]::NewLine
}
# Flutter's dynamic compileSdkVersion is supported; a fixed old SDK must be upgraded.
if ($gradle -match '(?m)\bcompileSdk(?:Version)?\s*(?:=\s*)?(\d+)\b' -and [int]$Matches[1] -lt 36) {
    $gradle = [regex]::Replace($gradle,'(?m)(\bcompileSdk(?:Version)?\s*(?:=\s*)?)\d+\b','${1}36')
}
# Optional Firebase Gradle plugin configuration. Fail closed on mismatched application ID.
$settings=$null; $settingsText=$null
if ($EnableFirebase) {
    $json = Join-Path $root 'android\app\google-services.json'
    if (!(Test-Path $json)) { throw 'Download the matching Android google-services.json from Firebase Console first.' }
    if ($gradle -notmatch '\bapplicationId\s*(?:=\s*)?["'']([^"'']+)["'']') { throw 'Cannot determine applicationId. Inspect app Gradle and Firebase configuration manually.' }
    $id=$Matches[1]
    $firebase=Get-Content $json -Raw | ConvertFrom-Json
    $actual=@($firebase.client | ForEach-Object { $_.client_info.android_client_info.package_name })
    if ($actual -notcontains $id) { throw "google-services.json does not contain the existing Android applicationId: $id" }
    $settingsKts=Join-Path $root 'android\settings.gradle.kts'
    $settingsGroovy=Join-Path $root 'android\settings.gradle'
    $skts=Test-Path $settingsKts
    $settings=if($skts){$settingsKts}else{$settingsGroovy}
    if (!(Test-Path $settings)) { throw 'Android settings Gradle file not found. Configure Google Services plugin manually.' }
    $settingsText=Get-Content $settings -Raw
    if ($settingsText -notmatch 'com\.google\.gms\.google-services') {
        $declaration=if($skts){'id("com.google.gms.google-services") version "4.4.4" apply false'}else{"id 'com.google.gms.google-services' version '4.4.4' apply false"}
        if ($settingsText -notmatch '(?m)^\s*plugins\s*\{') { throw 'Legacy Android settings Gradle layout. Configure Google Services plugin manually.' }
        $settingsText=([regex]'(?m)^(\s*plugins\s*\{)').Replace($settingsText,('$1'+[Environment]::NewLine+'    '+$declaration),1)
    }
    if ($gradle -notmatch 'com\.google\.gms\.google-services') {
        $declaration=if($kts){'id("com.google.gms.google-services")'}else{"id 'com.google.gms.google-services'"}
        if ($gradle -notmatch '(?m)^\s*plugins\s*\{') { throw 'Legacy app Gradle layout. Configure Google Services plugin manually.' }
        if ($gradle -match '(?m)^\s*id\s*\(?["'']com\.android\.application["'']\)?[^\r\n]*') {
            $gradle=([regex]'(?m)^(\s*id\s*\(?["'']com\.android\.application["'']\)?[^\r\n]*)').Replace($gradle,('$1'+[Environment]::NewLine+'    '+$declaration),1)
        } else {
            $gradle=([regex]'(?m)^(\s*plugins\s*\{)').Replace($gradle,('$1'+[Environment]::NewLine+'    '+$declaration),1)
        }
    }
}
# Manifest update is XML-aware and idempotent.
[xml]$xml = Get-Content $manifest -Raw
$ns='http://schemas.android.com/apk/res/android'
$android=$xml.manifest.application
if ($null -eq $android) { throw 'AndroidManifest.xml application node missing.' }
[void]$android.SetAttribute('label',$ns,'Smart ERP')
[void]$android.SetAttribute('icon',$ns,'@mipmap/ic_launcher')
[void]$android.SetAttribute('roundIcon',$ns,'@mipmap/ic_launcher_round')
foreach($permission in @('android.permission.POST_NOTIFICATIONS','android.permission.VIBRATE')){
    $existing=@($xml.manifest.'uses-permission' | Where-Object { $null -ne $_ -and $_.GetAttribute('name',$ns) -eq $permission })
    if ($existing.Count -eq 0){
        $node=$xml.CreateElement('uses-permission'); [void]$node.SetAttribute('name',$ns,$permission)
        [void]$xml.manifest.InsertBefore($node,$android)
    }
}
foreach($item in @(
    @{Name='com.google.firebase.messaging.default_notification_channel_id';Attribute='value';Value='smart_developer_erp_alerts'},
    @{Name='com.google.firebase.messaging.default_notification_icon';Attribute='resource';Value='@drawable/ic_sde_notification'}
)){
    $node=@($android.'meta-data' | Where-Object { $null -ne $_ -and $_.GetAttribute('name',$ns) -eq $item.Name }) | Select-Object -First 1
    if($null -eq $node){$node=$xml.CreateElement('meta-data');[void]$node.SetAttribute('name',$ns,$item.Name);[void]$android.AppendChild($node)}
    [void]$node.SetAttribute($item.Attribute,$ns,$item.Value)
}
# Four mutually exclusive, bundled launcher aliases target the same real activity.
# Never alter applicationId, auth data, notification components or unrelated filters.
$launcherAliases = [ordered]@{
    LauncherDefault='ic_launcher'
    LauncherErpDashboard='ic_launcher_erp_dashboard'
    LauncherSmartBuildings='ic_launcher_smart_buildings'
    LauncherErpNetwork='ic_launcher_erp_network'
}
$activity=@($android.activity | Where-Object { $null -ne $_ -and $_.GetAttribute('name',$ns) -in @('.MainActivity','com.bluemarketing.bluemarketing_employee.MainActivity') })
if($activity.Count -ne 1){throw 'Expected one existing Kotlin MainActivity for launcher alias setup.'}
$activity=$activity[0]
$targetActivity=$activity.GetAttribute('name',$ns)
function Test-LauncherFilter($filter) {
    $actions=@($filter.action | Where-Object { $null -ne $_ -and $_.GetAttribute('name',$ns) -eq 'android.intent.action.MAIN' })
    $categories=@($filter.category | Where-Object { $null -ne $_ -and $_.GetAttribute('name',$ns) -eq 'android.intent.category.LAUNCHER' })
    return $actions.Count -gt 0 -and $categories.Count -gt 0
}
foreach($filter in @($activity.'intent-filter' | Where-Object { $null -ne $_ })){
    if(Test-LauncherFilter $filter){
        if(@($filter.action).Count -ne 1 -or @($filter.category).Count -ne 1 -or $filter.data){
            throw 'A custom mixed launcher/deep link intent-filter requires manual review; no manifest changes saved.'
        }
        [void]$activity.RemoveChild($filter)
    }
}
# Do not remove another app entry point. Fail closed on unexpected launchers.
foreach($other in @($android.activity)+@($android.'activity-alias')){
    if($null -eq $other -or $other -eq $activity){continue}
    $name=$other.GetAttribute('name',$ns)
    if($name -match '^\.(LauncherDefault|LauncherErpDashboard|LauncherSmartBuildings|LauncherErpNetwork)$'){continue}
    foreach($filter in @($other.'intent-filter' | Where-Object { $null -ne $_ })){
        if(Test-LauncherFilter $filter){throw "Unexpected additional launcher component: $name"}
    }
}
# Recreate only our four known XML nodes so reruns are deterministic.
foreach($entry in $launcherAliases.GetEnumerator()){
    $name='.'+$entry.Key
    foreach($existing in @($android.'activity-alias' | Where-Object { $null -ne $_ -and $_.GetAttribute('name',$ns) -eq $name })){
        [void]$android.RemoveChild($existing)
    }
    $alias=$xml.CreateElement('activity-alias')
    [void]$alias.SetAttribute('name',$ns,$name)
    [void]$alias.SetAttribute('targetActivity',$ns,$targetActivity)
    [void]$alias.SetAttribute('label',$ns,'Smart ERP')
    [void]$alias.SetAttribute('icon',$ns,"@mipmap/$($entry.Value)")
    [void]$alias.SetAttribute('roundIcon',$ns,"@mipmap/$($entry.Value)_round")
    [void]$alias.SetAttribute('exported',$ns,'true')
    [void]$alias.SetAttribute('enabled',$ns, $(if($entry.Key -eq 'LauncherDefault'){'true'}else{'false'}))
    $filter=$xml.CreateElement('intent-filter')
    $action=$xml.CreateElement('action');[void]$action.SetAttribute('name',$ns,'android.intent.action.MAIN')
    $category=$xml.CreateElement('category');[void]$category.SetAttribute('name',$ns,'android.intent.category.LAUNCHER')
    [void]$filter.AppendChild($action);[void]$filter.AppendChild($category)
    [void]$alias.AppendChild($filter)
    [void]$android.AppendChild($alias)
}
# Stable public read-only URIs for non-sensitive admin-published audio.
# The provider accepts only immutable digest tone paths, never other app data.
$providerName='.EmployeeBrandingToneProvider'
$provider=@($android.provider | Where-Object { $null -ne $_ -and $_.GetAttribute('name',$ns) -eq $providerName }) | Select-Object -First 1
if($null -eq $provider){$provider=$xml.CreateElement('provider');[void]$android.AppendChild($provider)}
[void]$provider.SetAttribute('name',$ns,$providerName)
[void]$provider.SetAttribute('authorities',$ns,'${applicationId}.sde-branding')
[void]$provider.SetAttribute('exported',$ns,'true')
[void]$provider.SetAttribute('grantUriPermissions',$ns,'false')
# Disable Android cross-application synchronization of this provider.
[void]$provider.SetAttribute('syncable',$ns,'false')
# Add a method channel without overwriting an existing custom activity class.
$kotlinDir=Join-Path $root 'android\app\src\main\kotlin\com\bluemarketing\bluemarketing_employee'
$activityPath=Join-Path $kotlinDir 'MainActivity.kt'
$templatePath=Join-Path $root 'tools\android\EmployeeLauncherBranding.kt'
if (!(Test-Path $activityPath) -or !(Test-Path $templatePath)){throw 'Expected MainActivity.kt and launcher bridge template missing.'}
$activityText=Get-Content $activityPath -Raw
if ($activityText -notmatch '(?m)^\s*package\s+com\.bluemarketing\.bluemarketing_employee\s*$'){throw 'Unexpected MainActivity Kotlin package.'}
$bridgeCall='EmployeeLauncherBranding(applicationContext).attach(flutterEngine)'
if(!$activityText.Contains($bridgeCall)){
    if($activityText -match '\bconfigureFlutterEngine\s*\('){
        $superCall='super.configureFlutterEngine(flutterEngine)'
        if(!$activityText.Contains($superCall)){throw 'Custom configureFlutterEngine requires manual launcher bridge integration.'}
        $activityText=$activityText.Replace($superCall,($superCall+[Environment]::NewLine+'        '+$bridgeCall))
    }else{
        $activityPattern='(?s)(class\s+MainActivity\s*:\s*Flutter(?:Fragment)?Activity\(\))\s*(?:\{\s*\})?\s*$'
        if($activityText -notmatch $activityPattern){throw 'Custom MainActivity body requires manual configureFlutterEngine integration.'}
        $method=@'
 {
    override fun configureFlutterEngine(flutterEngine: io.flutter.embedding.engine.FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EmployeeLauncherBranding(applicationContext).attach(flutterEngine)
    }
}
'@
        $activityText=[regex]::Replace($activityText,$activityPattern,('$1'+$method))
    }
}
# Copy only the approved launcher resource filenames; do not replace other native files.
$launcherRes=Join-Path $root 'assets\android_launcher\res'
if (!(Test-Path (Join-Path $launcherRes 'mipmap-anydpi-v26\ic_launcher.xml'))) { throw 'Approved launcher icon resources missing. Pull the current Git branch first.' }
$targetRes=Join-Path $root 'android\app\src\main\res'
# Validate the complete set before copying any resource.
$allowedNames=@('sde_launcher.xml','sde_launcher_variants.xml')
foreach($base in $launcherAliases.Values){
    $allowedNames+=@("$base.png","${base}_round.png","${base}_foreground.png","$base.xml","${base}_round.xml")
    foreach($density in @('mdpi','hdpi','xhdpi','xxhdpi','xxxhdpi')){
        foreach($name in @("$base.png","${base}_round.png","${base}_foreground.png")){
            if(!(Test-Path (Join-Path $launcherRes "mipmap-$density\$name"))){throw "Missing bundled icon: mipmap-$density/$name"}
        }
    }
    foreach($name in @("$base.xml","${base}_round.xml")){
        if(!(Test-Path (Join-Path $launcherRes "mipmap-anydpi-v26\$name"))){throw "Missing adaptive bundled icon: $name"}
    }
}
foreach($resource in Get-ChildItem $launcherRes -Recurse -File){
    if($resource.Name -notin $allowedNames){throw "Unexpected launcher resource: $($resource.Name)"}
}
foreach ($dir in Get-ChildItem $launcherRes -Directory) {
    $to=Join-Path $targetRes $dir.Name
    New-Item -Path $to -ItemType Directory -Force | Out-Null
    foreach ($resource in Get-ChildItem $dir.FullName -File) {
        Copy-Item -LiteralPath $resource.FullName -Destination (Join-Path $to $resource.Name) -Force
    }
}
# White silhouette drawable; Android tints the system notification icon.
$drawable=Join-Path $root 'android\app\src\main\res\drawable'
New-Item -ItemType Directory -Path $drawable -Force | Out-Null
$icon=@'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp"
    android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF"
        android:pathData="M4,22V6L12,2L20,6V22H14V16H10V22ZM7,8V11H10V8ZM14,8V11H17V8ZM7,12V15H10V12ZM14,12V15H17V12Z" />
</vector>
'@
$utf8=New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $drawable 'ic_sde_notification.xml'),$icon,$utf8)
$raw=Join-Path $root 'android\app\src\main\res\raw'
New-Item -ItemType Directory -Path $raw -Force | Out-Null
[System.IO.File]::WriteAllText((Join-Path $raw 'sde_notification_keep.xml'),'<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/ic_sde_notification" />',$utf8)
[System.IO.File]::WriteAllText($app,$gradle,$utf8)
if($EnableFirebase){[System.IO.File]::WriteAllText($settings,$settingsText,$utf8)}
[System.IO.File]::WriteAllText($activityPath,$activityText,$utf8)
Copy-Item -LiteralPath $templatePath -Destination (Join-Path $kotlinDir 'EmployeeLauncherBranding.kt') -Force
$xml.Save($manifest)
Write-Host 'Smart ERP bundled launcher aliases/label and Smart Developer ERP notification channel/permission configured. Existing application ID and JDK unchanged.'
if($EnableFirebase){Write-Host 'Firebase Google Services Gradle plugin configured for the matching Android application.'}
