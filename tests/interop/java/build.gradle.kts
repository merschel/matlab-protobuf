// Interop program of protobuf-java for the tests of matlab-protobuf. The
// generated classes are written by protoc into gen/ (see ../run.sh).
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
plugins {
    application
}

repositories {
    mavenCentral()
}

dependencies {
    implementation("com.google.protobuf:protobuf-java:4.37.0")
    implementation("com.google.protobuf:protobuf-java-util:4.37.0")
}

sourceSets {
    main {
        java.srcDirs("src", "gen")
    }
}

application {
    mainClass.set("Interop")
}
