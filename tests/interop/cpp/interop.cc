// Interop program of the C++ library of protocol buffers for the tests of matlab-protobuf.
//
//   interop encode REFERENCE_FOLDER OUTPUT_FOLDER
//   interop check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// The generated code of all schemas is linked in; messages are found by
// their full name in the generated descriptor pool. See tests/interop/README.md
// for the contract that all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
#include <google/protobuf/descriptor.h>
#include <google/protobuf/dynamic_message.h>
#include <google/protobuf/io/coded_stream.h>
#include <google/protobuf/io/zero_copy_stream_impl_lite.h>
#include <google/protobuf/message.h>
#include <google/protobuf/util/json_util.h>

#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <memory>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace fs = std::filesystem;
using google::protobuf::Message;

namespace {

struct Case {
  std::string name, message, format, reread;
  bool valid;
};

std::string ReadFile(const fs::path& path) {
  std::ifstream stream(path, std::ios::binary);
  std::ostringstream content;
  content << stream.rdbuf();
  return content.str();
}

void WriteFile(const fs::path& path, const std::string& data) {
  std::ofstream(path, std::ios::binary) << data;
}

std::vector<Case> ReadCases(const fs::path& reference) {
  std::vector<Case> cases;
  std::istringstream rows(ReadFile(reference / "manifest.tsv"));
  std::string row;
  std::getline(rows, row);
  while (std::getline(rows, row)) {
    if (row.empty()) continue;
    std::vector<std::string> columns;
    std::istringstream cells(row);
    for (std::string cell; std::getline(cells, cell, '\t');) columns.push_back(cell);
    cases.push_back({columns[0], columns[1], columns[2], columns[4], columns[3] == "yes"});
  }
  return cases;
}

// Whether the program has a type. An input of a type that is missing is not
// rejected but skipped.
bool Knows(const std::string& type) {
  return google::protobuf::DescriptorPool::generated_pool()->FindMessageTypeByName(type) != nullptr;
}

std::unique_ptr<Message> NewMessage(const std::string& type) {
  const auto* descriptor = google::protobuf::DescriptorPool::generated_pool()->FindMessageTypeByName(type);
  if (descriptor == nullptr) throw std::runtime_error("unknown message " + type);
  return std::unique_ptr<Message>(
      google::protobuf::MessageFactory::generated_factory()->GetPrototype(descriptor)->New());
}

std::unique_ptr<Message> Parse(const std::string& type, const std::string& data, const std::string& format) {
  auto message = NewMessage(type);
  if (format == "json") {
    auto status = google::protobuf::util::JsonStringToMessage(data, message.get());
    if (!status.ok()) throw std::runtime_error(std::string(status.message()));
  } else if (!message->ParseFromString(data)) {
    throw std::runtime_error("ParseFromString failed");
  }
  return message;
}

std::string Serialize(const Message& message) {
  std::string data;
  google::protobuf::io::StringOutputStream stream(&data);
  google::protobuf::io::CodedOutputStream coded(&stream);
  coded.SetSerializationDeterministic(true);
  message.SerializeToCodedStream(&coded);
  coded.Trim();
  return data;
}

// Writes what the action returns to the target, or the error next to it with the suffix .error.
bool Write(const fs::path& target, const std::function<std::string()>& action, std::string* data = nullptr) {
  try {
    std::string result = action();
    WriteFile(target, result);
    if (data != nullptr) *data = result;
    return true;
  } catch (const std::exception& error) {
    std::string name = target.filename().string();
    if (name.size() > 6 && name.substr(name.size() - 6) == ".binpb") name.resize(name.size() - 6);
    WriteFile(target.parent_path() / (name + ".error"), error.what());
    return false;
  }
}

void Encode(const fs::path& reference, const fs::path& output) {
  fs::create_directories(output);
  for (const Case& c : ReadCases(reference)) {
    std::string data = ReadFile(reference / (c.name + "." + c.format));
    if (!c.valid) {
      if (!Knows(c.message)) continue;
      std::string verdict = "accept";
      try {
        Parse(c.message, data, c.format);
      } catch (const std::exception&) {
        verdict = "reject";
      }
      WriteFile(output / (c.name + ".verdict"), verdict);
      continue;
    }
    std::string binary;
    if (!Write(output / (c.name + ".binpb"), [&] { return Serialize(*Parse(c.message, data, c.format)); }, &binary)) {
      continue;
    }
    Write(output / (c.name + ".json"), [&] {
      std::string text;
      auto status = google::protobuf::util::MessageToJsonString(*Parse(c.message, binary, "binpb"), &text);
      if (!status.ok()) throw std::runtime_error(std::string(status.message()));
      return text;
    });
    if (c.reread != "-") {
      Write(output / (c.name + ".reread.binpb"), [&] { return Serialize(*Parse(c.reread, binary, "binpb")); });
    }
  }
}

void Check(const fs::path& reference, const fs::path& matlab, const fs::path& output) {
  fs::create_directories(output);
  for (const Case& c : ReadCases(reference)) {
    fs::path file = matlab / (c.name + ".binpb");
    if (!c.valid || !fs::exists(file)) continue;
    std::string binary = ReadFile(file);
    Write(output / (c.name + ".binpb"), [&] { return Serialize(*Parse(c.message, binary, "binpb")); });
    if (c.reread != "-") {
      Write(output / (c.name + ".reread.binpb"), [&] { return Serialize(*Parse(c.reread, binary, "binpb")); });
    }
    std::string text = ReadFile(matlab / (c.name + ".json"));
    Write(output / (c.name + ".json.binpb"), [&] { return Serialize(*Parse(c.message, text, "json")); });
  }
}

}  // namespace

int main(int argc, char** argv) {
  std::vector<std::string> args(argv + 1, argv + argc);
  if (args.size() >= 3 && args[0] == "encode") {
    Encode(args[1], args[2]);
  } else if (args.size() >= 4 && args[0] == "check") {
    Check(args[1], args[2], args[3]);
  } else {
    std::cerr << "usage: interop encode REFERENCE OUTPUT | check REFERENCE MATLAB OUTPUT\n";
    return 1;
  }
  return 0;
}
