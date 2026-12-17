#!/usr/bin/env python3
"""Generates the Tcl client from one of the kernel's contracts.

Reads schema/exponential-$CONTRACT.openapi.json (OpenAPI 3.1; CONTRACT=core|extended, default core) and writes exponentialcms/generated.tcl: the schema hash,
every schema of the contract as a dict (its fields, their types, which are required, the values of an enum) and every
operation (its HTTP method, its path, its parameters, its request body, the schema of its answer). exponentialcms/exponentialcms.tcl turns each
operation into a method of the client. Never edit the generated file: change this generator and run
scripts/generate.sh.

A construct of the contract this generator does not know is an error, never a guess: when the kernel's contract
starts using one, CI fails here and the generator learns it in the same pull request.
"""
import json
import os
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
# CONTRACT=core|extended picks the document, as in scripts/sync-contract.sh (default core)
CONTRACT = os.environ.get("CONTRACT", "core")
if CONTRACT not in ("core", "extended"):
    print(f"FAIL CONTRACT={CONTRACT}: use core or extended", file=sys.stderr)
    sys.exit(1)
SCHEMA_FILE = f"exponential-{CONTRACT}.openapi.json"
SCHEMA = ROOT / "schema" / SCHEMA_FILE
SOURCE = ROOT / "schema" / "SOURCE.json"
TARGET = ROOT / "exponentialcms" / "generated.tcl"
# Prose and validation keywords: the types do not check them (minimum and maximum of a parameter excepted), the API does
DOC_KEYS = {"description", "format", "minimum", "maximum", "deprecated", "example", "examples", "title", "default",
            "pattern", "minLength", "maxLength", "minItems", "maxItems", "uniqueItems", "exclusiveMinimum",
            "exclusiveMaximum", "multipleOf"}
METHODS = ("get", "post", "put", "patch", "delete")
# Method names of the client written by hand (and of TclOO): an operation must not take one of them.
RESERVED = {"call", "meta", "each_child", "resolve", "configure", "cget", "destroy", "eval", "unknown", "variable", "varname",
            "new", "create"}


def fail(message):
    print(f"FAIL {message}", file=sys.stderr)
    sys.exit(1)


def words(name):
    text = re.sub(r"[^A-Za-z0-9]+", " ", name)
    text = re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", text)
    text = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1 \2", text)
    return [w.lower() for w in text.split()]


def pascal(name):
    return "".join(w[:1].upper() + w[1:] for w in words(name))


def snake(name):
    ident = "_".join(words(name))
    return ident


def check_keys(schema, allowed, where):
    unknown = set(schema) - allowed - DOC_KEYS
    unknown = {k for k in unknown if not k.startswith("x-")}
    if unknown:
        fail(f"{where}: the generator does not know {sorted(unknown)}")


class Contract:
    def __init__(self, document):
        self.document = document
        self.types = {}  # name -> ("object", fields, description) | ("enum", values, description) | ("alias", ir, description)
        components = document.get("components", {})
        self.schemas = components.get("schemas", {})
        self.parameters = components.get("parameters", {})
        for name, schema in self.schemas.items():
            self.component(name, schema)
        self.operations = [self.operation(path, method, op)
                           for path, item in document["paths"].items()
                           for method, op in item.items()]

    def register(self, name, entry):
        if name in self.types:
            if self.types[name] == entry:
                return
            fail(f"two types are named {name}")
        self.types[name] = entry

    def component(self, name, schema):
        if "allOf" in schema:
            check_keys(schema, {"allOf"}, name)
            parts = schema["allOf"]
            if len(parts) != 1 or set(parts[0]) != {"$ref"}:
                fail(f"{name}: allOf is supported with one $ref only")
            self.register(name, ("alias", ("ref", self.ref_name(parts[0]["$ref"])), schema.get("description")))
            return
        ir = self.parse(schema, name)
        if ir != ("ref", name) and ir != ("enum", name):
            self.register(name, ("alias", ir, schema.get("description")))

    def ref_name(self, ref):
        prefix = "#/components/schemas/"
        if not ref.startswith(prefix) or ref[len(prefix):] not in self.schemas:
            fail(f"unknown $ref {ref}")
        return ref[len(prefix):]

    def parse(self, schema, hint):
        """The type of a schema: ("integer"), ("number"), ("boolean"), ("string"), ("datetime"), ("ref", name),
        ("enum", name), ("list", ir), ("map"), ("any") (a JSON value as it is: a oneOf of several shapes, a list of
        several types), ("null", ir)."""
        if "$ref" in schema:
            check_keys(schema, {"$ref"}, hint)
            return ("ref", self.ref_name(schema["$ref"]))
        if "oneOf" in schema:
            check_keys(schema, {"oneOf"}, hint)
            options = schema["oneOf"]
            rest = [o for o in options if o != {"type": "null"}]
            if len(rest) == 1:
                return ("null", self.parse(rest[0], hint))
            # several shapes: the JSON value as it is
            return ("null", ("any",)) if len(rest) < len(options) else ("any",)
        kind = schema.get("type")
        nullable = False
        if isinstance(kind, list):
            nullable = "null" in kind
            kinds = [k for k in kind if k != "null"]
            if len(kinds) != 1:
                # several types: the JSON value as it is
                return ("null", ("any",)) if nullable else ("any",)
            kind = kinds[0]
        if "enum" in schema:
            check_keys(schema, {"type", "enum"}, hint)
            if kind != "string":
                fail(f"{hint}: only string enums are supported")
            values = [v for v in schema["enum"] if v is not None]
            self.register(hint, ("enum", values, schema.get("description")))
            ir = ("enum", hint)
        elif kind in ("integer", "number", "boolean"):
            check_keys(schema, {"type"}, hint)
            ir = (kind,)
        elif kind == "string":
            check_keys(schema, {"type"}, hint)
            ir = ("datetime",) if schema.get("format") == "date-time" else ("string",)
        elif kind == "array":
            check_keys(schema, {"type", "items"}, hint)
            ir = ("list", self.parse(schema["items"], hint + "Item"))
        elif kind == "object":
            check_keys(schema, {"type", "properties", "required", "additionalProperties"}, hint)
            if schema.get("properties"):
                # additionalProperties false, true or a schema: the named properties are described; more keys are
                # allowed by the check of an answer anyway
                self.struct(hint, schema)
                ir = ("ref", hint)
            else:
                # no properties: a map, of any values (true, absent, false) or of typed values (a schema)
                if not isinstance(schema.get("additionalProperties", True), (bool, dict)):
                    fail(f"{hint}: additionalProperties is not supported as {schema['additionalProperties']!r}")
                ir = ("map",)
        else:
            fail(f"{hint}: the type {kind!r} is not supported")
        return ("null", ir) if nullable else ir

    def struct(self, name, schema):
        required = set(schema.get("required", []))
        fields = []
        self.register(name, ("object", fields, schema.get("description")))
        for prop, sub in schema["properties"].items():
            ir = self.parse(sub, name + pascal(prop))
            fields.append({"wire": prop, "ir": ir, "required": prop in required,
                           "description": sub.get("description"), "deprecated": sub.get("deprecated", False)})
        unknown = required - set(schema["properties"])
        if unknown:
            fail(f"{name}: required names unknown properties {sorted(unknown)}")

    def parameter(self, param, op_name):
        component = None
        if "$ref" in param:
            prefix = "#/components/parameters/"
            ref = param["$ref"]
            if not ref.startswith(prefix) or ref[len(prefix):] not in self.parameters:
                fail(f"unknown parameter {ref}")
            component = ref[len(prefix):]
            param = self.parameters[component]
        check_keys(param, {"name", "in", "required", "schema", "style", "explode"}, f"{op_name} parameter")
        where = param["in"]
        if where not in ("path", "query", "header"):
            fail(f"{op_name}: parameters in {where} are not supported")
        hint = component if component else op_name + pascal(param["name"])
        schema = param["schema"]
        ir = self.parse(schema, hint)
        if ir[0] == "list":
            # style form, explode false: the values comma separated
            if where != "query" or param.get("style", "form") != "form" or param.get("explode", True) is not False:
                fail(f"{op_name}: the list parameter {param['name']} is supported as style form, explode false only")
            if ir[1][0] not in ("integer", "number", "boolean", "string", "enum"):
                fail(f"{op_name}: the list parameter {param['name']} has items that are not supported")
            schema = schema["items"]
        elif ir[0] in ("map", "null", "ref", "any"):
            fail(f"{op_name}: the parameter {param['name']} has a type that is not supported")
        return {"wire": param["name"], "name": snake(param["name"]), "in": where,
                "required": where == "path" or param.get("required", False), "ir": ir,
                "minimum": schema.get("minimum"), "maximum": schema.get("maximum"),
                "description": param.get("description")}

    def operation(self, path, method, op):
        if method not in METHODS:
            fail(f"{method.upper()} {path}: the method is not supported")
        check_keys(op, {"operationId", "tags", "summary", "parameters", "requestBody", "responses", "security"}, path)
        op_id = op.get("operationId") or fail(f"{path}: no operationId")
        params = [self.parameter(p, pascal(op_id)) for p in op.get("parameters", [])]
        names = [p["name"] for p in params]
        if len(set(names)) != len(names) or "body" in names:
            fail(f"{op_id}: two parameters have the same Tcl name, or one is named body")
        body = None
        if "requestBody" in op:
            request = op["requestBody"]
            check_keys(request, {"required", "content"}, f"{op_id} request body")
            if set(request.get("content", {})) != {"application/json"}:
                fail(f"{op_id}: the request body is supported as application/json only")
            body_ir = self.parse(request["content"]["application/json"]["schema"], pascal(op_id) + "Request")
            if body_ir[0] not in ("ref", "map", "any"):
                fail(f"{op_id}: the request body is supported as an object only")
            body = {"ir": body_ir, "required": request.get("required", False)}
        ok = op["responses"].get("200") or fail(f"{op_id}: no 200 answer")
        content = ok.get("content", {}).get("application/json") or fail(f"{op_id}: the 200 answer is not JSON")
        result = self.parse(content["schema"], pascal(op_id) + "Result")
        segments = []
        for segment in path.strip("/").split("/"):
            match = re.fullmatch(r"\{(.+)\}", segment)
            if match:
                found = [p for p in params if p["in"] == "path" and p["wire"] == match.group(1)]
                if len(found) != 1:
                    fail(f"{op_id}: the path parameter {segment} is not described")
                segments.append(("param", found[0]["name"]))
            elif "{" in segment or "}" in segment:
                fail(f"{op_id}: the path segment {segment} is not supported")
            else:
                segments.append(("literal", segment))
        if snake(op_id) in RESERVED:
            fail(f"{op_id}: the method name {snake(op_id)} is reserved")
        return {"id": op_id, "method": snake(op_id), "http_method": method.upper(), "path": path,
                "summary": op.get("summary"), "params": params, "body": body, "result": result, "segments": segments}



WORD = re.compile(r"^[A-Za-z0-9_]+$")


def tcl_string(text):
    """A Tcl double-quoted word: no substitution happens, a brace never counts for the braces around it, and every
    character beyond ASCII is an escape, so the file reads the same in any system encoding."""
    out = []
    for ch in str(text):
        code = ord(ch)
        if ch in '\\"$[]{}':
            out.append("\\" + ch)
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\t":
            out.append("\\t")
        elif code < 32 or code >= 127:
            out.append(f"\\u{code:04X}" if code <= 0xFFFF else f"\\U{code:08X}")
        else:
            out.append(ch)
    return '"' + "".join(out) + '"'


def word(text):
    if not WORD.match(str(text)):
        fail(f"{text!r} is not a plain word")
    return str(text)


def tcl_type(ir):
    """A type as a Tcl dict literal: {kind integer}, {kind ref name Content}, {kind list of {...}}."""
    kind = ir[0]
    if kind in ("integer", "number", "boolean", "string", "datetime", "map", "any"):
        return "{kind " + kind + "}"
    if kind in ("ref", "enum"):
        return "{kind " + kind + " name " + word(ir[1]) + "}"
    if kind in ("list", "null"):
        return "{kind " + kind + " of " + tcl_type(ir[1]) + "}"
    fail(f"no Tcl type for {ir}")


def generate(contract, source):
    out = [f"# Generated by scripts/generate.py from schema/{SCHEMA_FILE} (schema {source['schemaHash']}).",
           "# Do not edit: change the generator and run scripts/generate.sh.",
           "#",
           "# The contract as data: the schema hash, every schema (schemas) and every operation (operations).",
           "# exponentialcms.tcl makes a client method of each operation.",
           "",
           "namespace eval ::exponentialcms::generated {",
           "    # The schema hash of the contract this client was generated from (X-Exponential-Schema).",
           f"    variable SCHEMA_HASH {tcl_string(source['schemaHash'])}",
           "",
           "    # Every schema by name: kind object (fields, in contract order), enum (values) or alias (type).",
           "    # A type is a dict: kind integer|number|boolean|string|datetime|map|any|ref|enum|list|null, name, of.",
           "    variable schemas [dict create]",
           "    variable operations [list]",
           "    variable fields",
           "    variable params",
           ""]
    for name in sorted(contract.types):
        entry = contract.types[name]
        description = tcl_string(entry[2] or "")
        if entry[0] == "object":
            out.append("    set fields [list]")
            for field in entry[1]:
                parts = [f"name {tcl_string(field['wire'])}", f"type {tcl_type(field['ir'])}",
                         f"required {1 if field['required'] else 0}",
                         f"deprecated {1 if field['deprecated'] else 0}",
                         f"description {tcl_string(field['description'] or '')}"]
                out.append(f"    lappend fields [dict create {' '.join(parts)}]")
            out.append(f"    dict set schemas {word(name)} [dict create kind object description {description} fields $fields]")
        elif entry[0] == "enum":
            values = " ".join(tcl_string(v) for v in entry[1])
            out.append(f"    dict set schemas {word(name)} [dict create kind enum description {description} values [list {values}]]")
        else:
            out.append(f"    dict set schemas {word(name)} [dict create kind alias description {description} type {tcl_type(entry[1])}]")
    out.append("")
    out.append("    # Every operation, in contract order: the method name, the HTTP method, the path segments ({literal x} or")
    out.append("    # {param name}), the parameters (the required ones are positional, in this order) and the request body")
    out.append("    # (body: required and type; JSON, positional after the parameters when it is required, else -body).")
    for op in contract.operations:
        out.append("    set params [list]")
        for p in op["params"]:
            parts = [f"name {word(p['name'])}", f"wire {tcl_string(p['wire'])}", f"location {p['in']}",
                     f"required {1 if p['required'] else 0}", f"type {tcl_type(p['ir'])}"]
            if p["minimum"] is not None:
                parts.append(f"minimum {p['minimum']}")
            if p["maximum"] is not None:
                parts.append(f"maximum {p['maximum']}")
            out.append(f"    lappend params [dict create {' '.join(parts)}]")
        segs = " ".join("{literal " + tcl_string(v) + "}" if kind == "literal" else "{param " + word(v) + "}"
                        for kind, v in op["segments"])
        body = ""
        if op["body"]:
            body = (f" body {{required {1 if op['body']['required'] else 0} "
                    f"type {tcl_type(op['body']['ir'])}}}")
        out.append(f"    lappend operations [dict create id {word(op['id'])} method {word(op['method'])} "
                   f"http_method {op['http_method']} "
                   f"path {tcl_string(op['path'])} summary {tcl_string(op['summary'] or op['id'])} "
                   f"segments [list {segs}] params $params{body} result {tcl_type(op['result'])}]")
    out.append("    unset fields params")
    out.append("}")
    return "\n".join(out) + "\n"


def main():
    document = json.loads(SCHEMA.read_text())
    if not str(document.get("openapi", "")).startswith("3.1"):
        fail("the contract is not OpenAPI 3.1")
    source = json.loads(SOURCE.read_text())
    contract = Contract(document)
    TARGET.write_text(generate(contract, source))
    print(f"PASS {len(contract.types)} types, {len(contract.operations)} operations, schema {source['schemaHash']}")


if __name__ == "__main__":
    main()
