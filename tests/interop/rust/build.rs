// Generates the code of the schemas that prost supports. The folders of the
// proto files come from the variable PROTO_PATH, separated by ":".
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
fn main() {
    let folders: Vec<String> = std::env::var("PROTO_PATH").unwrap().split(':').map(String::from).collect();
    let files = ["alltypes.proto", "legacy.proto", "wellknown.proto", "presence.proto", "edges.proto"];
    prost_build::Config::new().compile_protos(&files, &folders).unwrap();
    println!("cargo:rerun-if-env-changed=PROTO_PATH");
    println!("cargo:rerun-if-env-changed=PROTOC");
}
