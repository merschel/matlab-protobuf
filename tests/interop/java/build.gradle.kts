// Interop program of protobuf-java for the tests of matlab-protobuf. The
// generated classes are written by protoc into gen/ (see ../run.sh).
plugins {
    application
}

repositories {
    mavenCentral()
}

dependencies {
    implementation("com.google.protobuf:protobuf-java:4.36.2")
    implementation("com.google.protobuf:protobuf-java-util:4.36.2")
}

sourceSets {
    main {
        java.srcDirs("src", "gen")
    }
}

application {
    mainClass.set("Interop")
}
