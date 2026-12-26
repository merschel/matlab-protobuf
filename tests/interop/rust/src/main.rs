// Interop program of prost for the tests of matlab-protobuf.
//
//   interop encode REFERENCE_FOLDER OUTPUT_FOLDER
//   interop check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// prost has no JSON mapping of protocol buffers and no support for editions;
// it drops unknown fields. See tests/interop/README.md for the contract that
// all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
use prost::Message;
use std::fs;
use std::path::Path;

pub mod demo {
    pub mod alltypes {
        include!(concat!(env!("OUT_DIR"), "/demo.alltypes.rs"));
    }
    pub mod legacy {
        include!(concat!(env!("OUT_DIR"), "/demo.legacy.rs"));
    }
    pub mod wellknown {
        include!(concat!(env!("OUT_DIR"), "/demo.wellknown.rs"));
    }
    pub mod presence {
        include!(concat!(env!("OUT_DIR"), "/demo.presence.rs"));
    }
    pub mod edges {
        include!(concat!(env!("OUT_DIR"), "/demo.edges.rs"));
    }
}

fn again<T: Message + Default>(data: &[u8]) -> Result<Vec<u8>, String> {
    T::decode(data).map(|message| message.encode_to_vec()).map_err(|error| error.to_string())
}

// Reads DATA as the message NAME and writes it again.
fn roundtrip(name: &str, data: &[u8]) -> Result<Vec<u8>, String> {
    match name {
        "demo.alltypes.AllTypes" => again::<demo::alltypes::AllTypes>(data),
        "demo.legacy.Legacy" => again::<demo::legacy::Legacy>(data),
        "demo.legacy.NewerLegacy" => again::<demo::legacy::NewerLegacy>(data),
        "demo.wellknown.WellKnown" => again::<demo::wellknown::WellKnown>(data),
        "demo.presence.Blobs" => again::<demo::presence::Blobs>(data),
        "demo.presence.Texts" => again::<demo::presence::Texts>(data),
        "demo.edges.Edges" => again::<demo::edges::Edges>(data),
        "demo.edges.Older" => again::<demo::edges::Older>(data),
        "demo.edges.Newer" => again::<demo::edges::Newer>(data),
        _ => Err(format!("prost generated no code for {name}")),
    }
}

struct Case {
    name: String,
    message: String,
    format: String,
    valid: bool,
    reread: String,
}

fn read_cases(reference: &Path) -> Vec<Case> {
    let text = fs::read_to_string(reference.join("manifest.tsv")).unwrap();
    text.lines()
        .skip(1)
        .filter(|row| !row.is_empty())
        .map(|row| {
            let c: Vec<&str> = row.split('\t').collect();
            Case { name: c[0].into(), message: c[1].into(), format: c[2].into(), valid: c[3] == "yes", reread: c[4].into() }
        })
        .collect()
}

// Writes the result to TARGET, or the error next to it with the suffix .error.
fn write(target: &Path, result: Result<Vec<u8>, String>) -> Option<Vec<u8>> {
    match result {
        Ok(data) => {
            fs::write(target, &data).unwrap();
            Some(data)
        }
        Err(error) => {
            let name = target.file_name().unwrap().to_string_lossy().trim_end_matches(".binpb").to_string() + ".error";
            fs::write(target.with_file_name(name), error).unwrap();
            None
        }
    }
}

fn encode(reference: &Path, output: &Path) {
    fs::create_dir_all(output).unwrap();
    for c in read_cases(reference) {
        let target = output.join(&c.name);
        if c.format == "json" {
            if c.valid {
                fs::write(target.with_extension("error"), "prost has no JSON mapping of protocol buffers").unwrap();
            }
            continue;
        }
        let data = fs::read(reference.join(format!("{}.binpb", c.name))).unwrap();
        if !c.valid {
            let verdict = if roundtrip(&c.message, &data).is_ok() { "accept" } else { "reject" };
            fs::write(target.with_extension("verdict"), verdict).unwrap();
            continue;
        }
        if let Some(binary) = write(&output.join(format!("{}.binpb", c.name)), roundtrip(&c.message, &data)) {
            if c.reread != "-" {
                write(&output.join(format!("{}.reread.binpb", c.name)), roundtrip(&c.reread, &binary));
            }
        }
    }
}

fn check(reference: &Path, matlab: &Path, output: &Path) {
    fs::create_dir_all(output).unwrap();
    for c in read_cases(reference) {
        let Ok(binary) = fs::read(matlab.join(format!("{}.binpb", c.name))) else { continue };
        if !c.valid {
            continue;
        }
        write(&output.join(format!("{}.binpb", c.name)), roundtrip(&c.message, &binary));
        if c.reread != "-" {
            write(&output.join(format!("{}.reread.binpb", c.name)), roundtrip(&c.reread, &binary));
        }
    }
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    match args[1].as_str() {
        "encode" => encode(Path::new(&args[2]), Path::new(&args[3])),
        "check" => check(Path::new(&args[2]), Path::new(&args[3]), Path::new(&args[4])),
        mode => panic!("unknown mode {mode}"),
    }
}
