<?php
// Interop program of google/protobuf for PHP for the tests of matlab-protobuf.
//
//   php interop.php encode REFERENCE_FOLDER OUTPUT_FOLDER
//   php interop.php check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
//
// protoc writes the generated classes into gen/ (see ../run.sh). The types of
// a file that protoc cannot translate for PHP have no class; their cases count
// as skipped.
// See tests/interop/README.md for the contract that all languages follow.
//
// Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause

require __DIR__ . '/vendor/autoload.php';

use Google\Protobuf\Internal\DescriptorPool;

// Loading the metadata of a file registers its types in the generated pool.
foreach (glob(__DIR__ . '/gen/GPBMetadata/*.php') as $file) {
    $class = 'GPBMetadata\\' . basename($file, '.php');
    $class::initOnce();
}

function message_class(string $type): string
{
    $descriptor = DescriptorPool::getGeneratedPool()->getDescriptorByProtoName($type);
    if ($descriptor === null) {
        throw new RuntimeException("protoc generated no PHP code for $type");
    }
    return $descriptor->getClass();
}

function parse(string $type, string $data, string $format)
{
    $class = message_class($type);
    $message = new $class();
    if ($format === 'json') {
        $message->mergeFromJsonString($data);
    } else {
        $message->mergeFromString($data);
    }
    return $message;
}

// Writes what the action returns to the target, or the error next to it with the suffix .error.
function write_file(string $target, callable $action): ?string
{
    try {
        $data = $action();
        file_put_contents($target, $data);
        return $data;
    } catch (Throwable $error) {
        file_put_contents(preg_replace('/\.binpb$/', '', $target) . '.error', get_class($error) . ': ' . $error->getMessage());
        return null;
    }
}

function read_cases(string $reference): array
{
    $rows = array_slice(array_filter(explode("\n", file_get_contents("$reference/manifest.tsv"))), 1);
    return array_map(fn ($row) => explode("\t", $row), $rows);
}

function encode(string $reference, string $output): void
{
    @mkdir($output, 0777, true);
    foreach (read_cases($reference) as [$name, $type, $format, $valid, $reread]) {
        $data = file_get_contents("$reference/$name.$format");
        $target = "$output/$name";
        if ($valid !== 'yes') {
            try {
                message_class($type);
            } catch (RuntimeException $missing) {
                // No PHP class, e.g. for proto2 with groups: no verdict either.
                continue;
            }
            try {
                parse($type, $data, $format);
                $verdict = 'accept';
            } catch (Throwable $error) {
                $verdict = 'reject ' . get_class($error);
            }
            file_put_contents("$target.verdict", $verdict);
            continue;
        }
        $binary = write_file("$target.binpb", fn () => parse($type, $data, $format)->serializeToString());
        if ($binary === null) {
            continue;
        }
        write_file("$target.json", fn () => parse($type, $binary, 'binpb')->serializeToJsonString());
        if ($reread !== '-') {
            write_file("$target.reread.binpb", fn () => parse($reread, $binary, 'binpb')->serializeToString());
        }
    }
}

function check(string $reference, string $matlab, string $output): void
{
    @mkdir($output, 0777, true);
    foreach (read_cases($reference) as [$name, $type, $format, $valid, $reread]) {
        if ($valid !== 'yes' || !is_file("$matlab/$name.binpb")) {
            continue;
        }
        $binary = file_get_contents("$matlab/$name.binpb");
        write_file("$output/$name.binpb", fn () => parse($type, $binary, 'binpb')->serializeToString());
        if ($reread !== '-') {
            write_file("$output/$name.reread.binpb", fn () => parse($reread, $binary, 'binpb')->serializeToString());
        }
        $text = file_get_contents("$matlab/$name.json");
        write_file("$output/$name.json.binpb", fn () => parse($type, $text, 'json')->serializeToString());
    }
}

[$_, $mode, $reference, $folder] = $argv;
if ($mode === 'encode') {
    encode($reference, $folder);
} elseif ($mode === 'check') {
    check($reference, $folder, $argv[4]);
} else {
    throw new RuntimeException("unknown mode $mode");
}
