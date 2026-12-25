// Interop program of the Go library of protocol buffers (google.golang.org/protobuf)
// for the tests of matlab-protobuf.
//
//	interop encode REFERENCE_FOLDER OUTPUT_FOLDER
//	interop check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// The generated packages register their types; messages are found by their
// full name. See tests/interop/README.md for the contract that all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"google.golang.org/protobuf/encoding/protojson"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/reflect/protoreflect"
	"google.golang.org/protobuf/reflect/protoregistry"

	_ "interop/gen/alltypes"
	_ "interop/gen/edges"
	_ "interop/gen/legacy"
	_ "interop/gen/maps"
	_ "interop/gen/modern"
	_ "interop/gen/presence"
	_ "interop/gen/wellknown"
)

type testCase struct {
	name, message, format, reread string
	valid                         bool
}

func readCases(reference string) []testCase {
	data, err := os.ReadFile(filepath.Join(reference, "manifest.tsv"))
	if err != nil {
		panic(err)
	}
	var cases []testCase
	for _, row := range strings.Split(string(data), "\n")[1:] {
		if row == "" {
			continue
		}
		c := strings.Split(row, "\t")
		cases = append(cases, testCase{name: c[0], message: c[1], format: c[2], valid: c[3] == "yes", reread: c[4]})
	}
	return cases
}

// knows tells whether the program has a type. An input of a type that is
// missing is not rejected but skipped.
func knows(name string) bool {
	_, err := protoregistry.GlobalTypes.FindMessageByName(protoreflect.FullName(name))
	return err == nil
}

func parse(name string, data []byte, format string) (proto.Message, error) {
	messageType, err := protoregistry.GlobalTypes.FindMessageByName(protoreflect.FullName(name))
	if err != nil {
		return nil, err
	}
	message := messageType.New().Interface()
	if format == "json" {
		err = protojson.Unmarshal(data, message)
	} else {
		err = proto.Unmarshal(data, message)
	}
	return message, err
}

func again(name string, data []byte, format string) ([]byte, error) {
	message, err := parse(name, data, format)
	if err != nil {
		return nil, err
	}
	return proto.MarshalOptions{Deterministic: true}.Marshal(message)
}

// write stores what action returns in target, or the error next to it with the suffix .error.
func write(target string, action func() ([]byte, error)) []byte {
	data, err := action()
	if err != nil {
		os.WriteFile(strings.TrimSuffix(target, ".binpb")+".error", []byte(err.Error()), 0o644)
		return nil
	}
	os.WriteFile(target, data, 0o644)
	return data
}

func encode(reference, output string) {
	os.MkdirAll(output, 0o755)
	for _, c := range readCases(reference) {
		data, _ := os.ReadFile(filepath.Join(reference, c.name+"."+c.format))
		target := filepath.Join(output, c.name)
		if !c.valid {
			if !knows(c.message) {
				continue
			}
			verdict := "accept"
			if _, err := parse(c.message, data, c.format); err != nil {
				verdict = "reject"
			}
			os.WriteFile(target+".verdict", []byte(verdict), 0o644)
			continue
		}
		binary := write(target+".binpb", func() ([]byte, error) { return again(c.message, data, c.format) })
		if binary == nil {
			continue
		}
		write(target+".json", func() ([]byte, error) {
			message, err := parse(c.message, binary, "binpb")
			if err != nil {
				return nil, err
			}
			return protojson.Marshal(message)
		})
		if c.reread != "-" {
			write(target+".reread.binpb", func() ([]byte, error) { return again(c.reread, binary, "binpb") })
		}
	}
}

func check(reference, matlab, output string) {
	os.MkdirAll(output, 0o755)
	for _, c := range readCases(reference) {
		binary, err := os.ReadFile(filepath.Join(matlab, c.name+".binpb"))
		if !c.valid || err != nil {
			continue
		}
		target := filepath.Join(output, c.name)
		write(target+".binpb", func() ([]byte, error) { return again(c.message, binary, "binpb") })
		if c.reread != "-" {
			write(target+".reread.binpb", func() ([]byte, error) { return again(c.reread, binary, "binpb") })
		}
		text, _ := os.ReadFile(filepath.Join(matlab, c.name+".json"))
		write(target+".json.binpb", func() ([]byte, error) { return again(c.message, text, "json") })
	}
}

func main() {
	switch os.Args[1] {
	case "encode":
		encode(os.Args[2], os.Args[3])
	case "check":
		check(os.Args[2], os.Args[3], os.Args[4])
	default:
		fmt.Fprintln(os.Stderr, "unknown mode", os.Args[1])
		os.Exit(1)
	}
}
