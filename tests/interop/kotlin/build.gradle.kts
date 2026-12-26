// Interop program of protobuf-kotlin for the tests of matlab-protobuf. protoc
// writes the Java classes and their Kotlin extensions into gen/ (see ../run.sh).
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
plugins {
    kotlin("jvm") version "2.3.20"
    application
}

repositories {
    mavenCentral()
}

dependencies {
    implementation("com.google.protobuf:protobuf-java:4.37.0")
    implementation("com.google.protobuf:protobuf-java-util:4.37.0")
    implementation("com.google.protobuf:protobuf-kotlin:4.37.0")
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
