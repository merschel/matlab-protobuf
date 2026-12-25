# Interop program of ProtoBuf.jl for the tests of matlab-protobuf.
#
#   julia --project=. interop.jl encode REFERENCE_FOLDER OUTPUT_FOLDER
#   julia --project=. interop.jl check  REFERENCE_FOLDER MATLAB_FOLDER OUTPUT_FOLDER
#
# ProtoBuf.jl generates its code with its own parser (see ../run.sh). It has
# no JSON mapping of protocol buffers, does not read editions and drops unknown
# fields. See tests/interop/README.md for the contract that all languages follow.
#
# Copyright (c) 2026, merschel. SPDX-License-Identifier: BSD-3-Clause
using ProtoBuf

include(joinpath(@__DIR__, "gen", "demo", "demo.jl"))

struct Case
    name::String
    message::String
    format::String
    valid::Bool
    reread::String
end

function read_cases(reference)
    rows = filter(!isempty, readlines(joinpath(reference, "manifest.tsv")))[2:end]
    return [Case(c[1], c[2], c[3], c[4] == "yes", c[5]) for c in split.(rows, '\t')]
end

# The type of a message from its full proto name, e.g. demo.alltypes.AllTypes.
function message_type(name)
    parts = split(name, '.')
    container = getfield(Main, Symbol(parts[1]))
    for part in parts[2:end-1]
        isdefined(container, Symbol(part)) || error("ProtoBuf.jl generated no code for $name")
        container = getfield(container, Symbol(part))
    end
    return getfield(container, Symbol(parts[end]))
end

function parse_message(type, data)
    return ProtoBuf.decode(ProtoBuf.ProtoDecoder(IOBuffer(data)), message_type(type))
end

function serialize(message)
    io = IOBuffer()
    ProtoBuf.encode(ProtoBuf.ProtoEncoder(io), message)
    return take!(io)
end

# Writes what the action returns to the target, or the error next to it with the suffix .error.
function write_file(action, target)
    try
        data = action()
        write(target, data)
        return data
    catch error
        write(replace(target, r"\.binpb$" => "") * ".error", first(sprint(showerror, error), 500))
        return nothing
    end
end

function encode_all(reference, output)
    mkpath(output)
    for c in read_cases(reference)
        target = joinpath(output, c.name)
        if c.format == "json"
            c.valid && write(target * ".error", "ProtoBuf.jl has no JSON mapping of protocol buffers")
            continue
        end
        data = read(joinpath(reference, c.name * ".binpb"))
        if !c.valid
            verdict = try
                parse_message(c.message, data)
                "accept"
            catch
                "reject"
            end
            write(target * ".verdict", verdict)
            continue
        end
        binary = write_file(() -> serialize(parse_message(c.message, data)), target * ".binpb")
        if binary !== nothing && c.reread != "-"
            write_file(() -> serialize(parse_message(c.reread, binary)), target * ".reread.binpb")
        end
    end
end

function check_all(reference, matlab, output)
    mkpath(output)
    for c in read_cases(reference)
        file = joinpath(matlab, c.name * ".binpb")
        (c.valid && isfile(file)) || continue
        binary = read(file)
        target = joinpath(output, c.name)
        write_file(() -> serialize(parse_message(c.message, binary)), target * ".binpb")
        if c.reread != "-"
            write_file(() -> serialize(parse_message(c.reread, binary)), target * ".reread.binpb")
        end
    end
end

if ARGS[1] == "encode"
    encode_all(ARGS[2], ARGS[3])
elseif ARGS[1] == "check"
    check_all(ARGS[2], ARGS[3], ARGS[4])
else
    error("unknown mode $(ARGS[1])")
end
