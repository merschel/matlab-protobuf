// Interop program of protobuf-kotlin for the tests of matlab-protobuf. protoc
// writes the Java classes and their Kotlin extensions into gen/ (see ../run.sh).
plugins {
    kotlin("jvm") version "2.3.20"
    application
}

repositories {
    mavenCentral()
}

dependencies {
    implementation("com.google.protobuf:protobuf-java:4.36.2")
    implementation("com.google.protobuf:protobuf-java-util:4.36.2")
    implementation("com.google.protobuf:protobuf-kotlin:4.36.2")
}

sourceSets {
    main {
        java.srcDirs("gen")
        kotlin.srcDirs("src", "gen")
    }
}

kotlin {
    jvmToolchain(25)
}

application {
    mainClass.set("InteropKt")
}
