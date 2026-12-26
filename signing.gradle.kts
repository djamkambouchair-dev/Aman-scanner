
android {
    defaultConfig { targetSdk = 36 }
    signingConfigs {
        create("upload") {
            storeFile = file("upload.jks")
            storePassword = System.getenv("KEYSTORE_PASSWORD")
            keyAlias = System.getenv("KEY_ALIAS")
            keyPassword = System.getenv("KEY_PASSWORD")
        }
    }
    buildTypes {
        getByName("release") {
            if (file("upload.jks").exists()) {
                signingConfig = signingConfigs.getByName("upload")
            }
        }
    }
}
