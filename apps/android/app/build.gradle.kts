plugins { id("com.android.application"); id("org.jetbrains.kotlin.android"); id("org.jetbrains.kotlin.plugin.compose"); id("org.jetbrains.kotlin.plugin.serialization") }
val withNative = providers.gradleProperty("withNative").orNull == "true"
android {
    namespace = "io.magicmobile.android"
    testBuildType = providers.gradleProperty("androidTestBuildType").orNull ?: "debug"
    compileSdk = 35
    ndkVersion = "28.2.13676358"
    defaultConfig {
        applicationId = "com.calebfeliciano.magicmobile.android"
        minSdk = 26
        targetSdk = 35
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        versionCode = providers.gradleProperty("androidVersionCode").orNull?.toInt() ?: 2026122901
        versionName = providers.gradleProperty("androidVersionName").orNull ?: "0.1.1"
        buildConfigField("int", "RELEASE_BUILD", "60")
        ndk { abiFilters += "arm64-v8a" }
        buildConfigField("boolean", "NATIVE_ENGINE", withNative.toString())
        val relayURL = providers.gradleProperty("relayUrl").orNull ?: "https://magicmobile-relay.calebjfeliciano.workers.dev"
        require(relayURL.startsWith("https://")) { "The table relay must use HTTPS" }
        buildConfigField("String", "RELAY_URL", "\"$relayURL\"")
        if(withNative) externalNativeBuild { cmake { arguments += "-DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON" } }
    }
    buildFeatures { compose = true; buildConfig = true }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17; isCoreLibraryDesugaringEnabled = true }
    kotlinOptions { jvmTarget = "17" }
    if(withNative) externalNativeBuild { cmake { path = file("src/main/cpp/CMakeLists.txt"); version = "3.22.1" } }
    sourceSets["main"].assets.srcDir(layout.buildDirectory.dir("generated/magicmobile-assets"))
    sourceSets["main"].assets.srcDir(layout.buildDirectory.dir("generated/magicmobile-audio"))
    sourceSets["main"].assets.srcDir(layout.buildDirectory.dir("generated/magicmobile-d20"))
    sourceSets["main"].res.srcDir(layout.buildDirectory.dir("generated/magicmobile-res"))
    // Compress the large AOT engine in the download; Android extracts its aligned
    // ELF at install time. The actual native ABI is unchanged.
    packaging { jniLibs { useLegacyPackaging = true; keepDebugSymbols += "**/libmmengine.so" } }
    val releaseStore = providers.environmentVariable("MM_ANDROID_KEYSTORE").orNull
    if(releaseStore != null) signingConfigs.create("distribution") {
        storeFile = file(releaseStore)
        storePassword = providers.environmentVariable("MM_ANDROID_STORE_PASSWORD").get()
        keyAlias = providers.environmentVariable("MM_ANDROID_KEY_ALIAS").orNull ?: "magicmobile"
        keyPassword = providers.environmentVariable("MM_ANDROID_KEY_PASSWORD").get()
    }
    buildTypes { debug { applicationIdSuffix = providers.gradleProperty("androidDebugSuffix").orNull ?: ".debug" }; release {
        // R8 removes unused library code; the app's own code is kept whole and nothing is renamed
        // (proguard-rules.pro). Resources are not shrunk: art is looked up by name (tavern_rank_*, tavern_room_*).
        isMinifyEnabled = true
        isShrinkResources = false
        proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        testProguardFiles("proguard-test-rules.pro")
        if(releaseStore != null) signingConfig = signingConfigs.getByName("distribution")
    } }
}
val prepareAssets by tasks.registering(Exec::class) {
    val script = rootProject.file("../../scripts/android/prepare_assets.py")
    inputs.file(script)
    inputs.file(rootProject.file("../ios/MagicMobile/Resources/ondevice-catalogue.json"))
    inputs.file(rootProject.file("../ios/MagicMobile/PreconCatalog.swift"))
    inputs.file(rootProject.file("../ios/MagicMobile/Resources/commander-brackets.json"))
    inputs.file(rootProject.file("../ios/MagicMobile/Resources/ai-decks.json"))
    // The deck builder's combos and prices (scripts/decks/build_deck_data.py).
    inputs.file(rootProject.file("../ios/MagicMobile/Resources/deck-combos.json"))
    inputs.file(rootProject.file("../ios/MagicMobile/Resources/deck-recommendations.json"))
    inputs.file(rootProject.file("../ios/MagicMobile/Resources/card-faces.json"))
    inputs.file(rootProject.file("../ios/MagicMobile/Resources/card-prices.json"))
    inputs.files(rootProject.file("../ios/MagicMobile/Resources/tavern-room.json")).optional()
    inputs.dir(rootProject.file("../ios/MagicMobile/Resources/Lessons"))
    outputs.dir(layout.buildDirectory.dir("generated/magicmobile-assets"))
    commandLine("python3",script.absolutePath, rootProject.file("../..").absolutePath,layout.buildDirectory.dir("generated/magicmobile-assets").get().asFile.absolutePath)
}
// Sync, not Copy: drawables that stop being generated (the old background PNGs) must be removed,
// or they collide with src/main/res in existing build directories.
val prepareBrandAssets by tasks.registering(Sync::class) {
    val catalogue = rootProject.file("../ios/MagicMobile/Assets.xcassets")
    // The iOS asset catalogue is the source for the icon, launch mark and tavern art. The classic board
    // and menu backgrounds are lossy WebP in src/main/res/drawable (iOS ships JPEGs of the same art).
    into(layout.buildDirectory.dir("generated/magicmobile-res"))
    from(File(catalogue, "LaunchMark.imageset/launch-mark@3x.png")) { into("drawable"); rename { "launch_mark.png" } }
    // Walnut Tavern art (iOS builds 23-26), unscaled: the plates are drawn to fill the screen and the
    // UI kit sprites (rendered at 3 px per point) are drawn at explicit sizes, so density scaling
    // would only waste memory. The launcher icon is the iOS icon (mipmap-anydpi-v26/ic_launcher.xml).
    from(File(catalogue, "AppIcon.appiconset/AppIcon-1024.png")) { into("drawable-nodpi"); rename { "magicmobile_icon.png" } }
    from(catalogue) {
        include("battlefield-tavern-portrait.imageset/*.jpg", "battlefield-tavern-landscape.imageset/*.jpg",
            "menu-backdrop-tavern.imageset/*.jpg", "tavern-room-*.imageset/*.jpg", "tavern-*.imageset/*.png",
            // The Arena board's leaning tables (tavern-arena-landscape.jpg becomes R.drawable.tavern_arena_landscape).
            "tavern-arena-*.imageset/*.jpg",
            // The Arena home page's art (1252 px crops): home-art-ur-dragon.jpg becomes R.drawable.home_art_ur_dragon.
            "home-art-*.imageset/*.jpg")
        // Android resource names are lowercase with underscores: tavern-mana-B -> tavern_mana_b.
        eachFile { path = "drawable-nodpi/" + name.replace('-', '_').lowercase() }
        includeEmptyDirs = false
    }
    // The spell book's opening and closing films (scripts/brand/install_grimoire.sh): grimoire-open-portrait.mp4
    // becomes R.raw.grimoire_open_portrait.
    from(rootProject.file("../ios/MagicMobile/Resources/Grimoire")) {
        include("*.mp4")
        eachFile { path = "raw/" + name.replace('-', '_').lowercase() }
        includeEmptyDirs = false
    }
}
// The starting roll's dice (scripts/brand/d20.py, installed by scripts/brand/install_d20.sh): the die, the tavern
// tables and soft discs as .glb, the face list and the recorded throws as JSON. Both apps read these same files.
val prepareD20Assets by tasks.registering(Sync::class) {
    from(rootProject.file("../ios/MagicMobile/Resources/D20")) { include("*.glb", "*.json") }
    into(layout.buildDirectory.dir("generated/magicmobile-d20/d20"))
}
val prepareAudio by tasks.registering(Exec::class) {
    val script = rootProject.file("../../scripts/android/prepare_audio.py")
    inputs.file(script)
    inputs.dir(rootProject.file("../ios/MagicMobile/Resources/Audio"))
    outputs.dir(layout.buildDirectory.dir("generated/magicmobile-audio"))
    commandLine("python3", script.absolutePath, rootProject.file("../..").absolutePath,
        layout.buildDirectory.dir("generated/magicmobile-audio").get().asFile.absolutePath)
}
tasks.named("preBuild").configure { dependsOn(prepareAssets,prepareBrandAssets,prepareAudio,prepareD20Assets) }
if(withNative) {
    val verifyNative by tasks.registering(Exec::class) {
        commandLine("python3",rootProject.file("../../scripts/android/verify_native.py").absolutePath,rootProject.file("../..").absolutePath)
    }
    tasks.named("preBuild").configure { dependsOn(verifyNative) }
}
dependencies {
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("junit:junit:4.13.2")
    testImplementation("junit:junit:4.13.2")
    implementation(project(":core"))
    implementation(platform("androidx.compose:compose-bom:2024.12.01"))
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.compose.animation:animation")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    // WebSocket client for the cross-play table relay.
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    // Google sign-in for the profile (social/GoogleSignIn.kt): Android's Credential Manager with Google's ID token option.
    implementation("androidx.credentials:credentials:1.3.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.3.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")
    // The starting roll's 3D table: Google Filament renders the d20 and the tavern table; gltfio reads the .glb
    // models. Only the arm64 libraries ship (abiFilters above), about 3 MB.
    implementation("com.google.android.filament:filament-android:1.75.1")
    implementation("com.google.android.filament:gltfio-android:1.75.1")
    // Voice chat at online tables (ondevice/VoiceRoom.kt, docs/VOICE_CHAT.md): Agora's basic voice SDK, the version iOS uses.
    // Only its arm64 library ships (abiFilters above), about 14 MB.
    implementation("io.agora.rtc:voice-rtc-basic:4.6.4")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
tasks.register<JavaExec>("artworkCatalogueChecks") {
    dependsOn("testDebugUnitTest")
    classpath = files(layout.buildDirectory.dir("tmp/kotlin-classes/debugUnitTest"),
        layout.buildDirectory.dir("intermediates/javac/debugUnitTest/compileDebugUnitTestJavaWithJavac/classes")) +
        configurations["debugUnitTestRuntimeClasspath"]
    mainClass.set("io.magicmobile.android.ArtworkCatalogueChecksKt")
}
