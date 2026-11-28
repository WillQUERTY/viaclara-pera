#pragma once
#include "network_engine.h"

#include <cctype>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iomanip>
#include <map>
#include <sstream>
#include <stdexcept>
#include <string>
#include <variant>
#include <vector>

namespace pera::json {

struct Value;
using Array = std::vector<Value>;
using Object = std::map<std::string, Value>;

struct Value {
    using Storage = std::variant<std::nullptr_t, bool, std::int64_t, double, std::string, Array, Object>;
    Storage data = nullptr;

    Value() = default;
    Value(std::nullptr_t) : data(nullptr) {}
    Value(bool b) : data(b) {}
    Value(std::int64_t i) : data(i) {}
    Value(int i) : data(static_cast<std::int64_t>(i)) {}
    Value(double d) : data(d) {}
    Value(std::string s) : data(std::move(s)) {}
    Value(const char* s) : data(std::string(s)) {}
    Value(Array a) : data(std::move(a)) {}
    Value(Object o) : data(std::move(o)) {}

    [[nodiscard]] bool is_null() const { return std::holds_alternative<std::nullptr_t>(data); }
    [[nodiscard]] bool is_bool() const { return std::holds_alternative<bool>(data); }
    [[nodiscard]] bool is_int() const { return std::holds_alternative<std::int64_t>(data); }
    [[nodiscard]] bool is_double() const { return std::holds_alternative<double>(data); }
    [[nodiscard]] bool is_number() const { return is_int() || is_double(); }
    [[nodiscard]] bool is_string() const { return std::holds_alternative<std::string>(data); }
    [[nodiscard]] bool is_array() const { return std::holds_alternative<Array>(data); }
    [[nodiscard]] bool is_object() const { return std::holds_alternative<Object>(data); }

    [[nodiscard]] bool as_bool() const { return std::get<bool>(data); }
    [[nodiscard]] std::int64_t as_int() const {
        if (is_int()) return std::get<std::int64_t>(data);
        if (is_double()) {
            const double d = std::get<double>(data);
            if (std::floor(d) == d) return static_cast<std::int64_t>(d);
        }
        throw std::runtime_error("JSON value is not an integer");
    }
    [[nodiscard]] double as_double() const {
        if (is_double()) return std::get<double>(data);
        if (is_int()) return static_cast<double>(std::get<std::int64_t>(data));
        throw std::runtime_error("JSON value is not a number");
    }
    [[nodiscard]] const std::string& as_string() const { return std::get<std::string>(data); }
    [[nodiscard]] const Array& as_array() const { return std::get<Array>(data); }
    [[nodiscard]] const Object& as_object() const { return std::get<Object>(data); }
    [[nodiscard]] Array& as_array() { return std::get<Array>(data); }
    [[nodiscard]] Object& as_object() { return std::get<Object>(data); }
};

class Parser {
public:
    explicit Parser(const std::string& src) : src_(src) {}

    Value parse() {
        skip_ws();
        Value v = parse_value();
        skip_ws();
        if (pos_ != src_.size()) throw std::runtime_error("Trailing characters in JSON");
        return v;
    }

private:
    const std::string& src_;
    std::size_t pos_ = 0;

    void skip_ws() {
        while (pos_ < src_.size() && std::isspace(static_cast<unsigned char>(src_[pos_]))) ++pos_;
    }

    char peek() const {
        if (pos_ >= src_.size()) throw std::runtime_error("Unexpected end of JSON");
        return src_[pos_];
    }

    char get() {
        if (pos_ >= src_.size()) throw std::runtime_error("Unexpected end of JSON");
        return src_[pos_++];
    }

    Value parse_value() {
        skip_ws();
        const char c = peek();
        if (c == '{') return parse_object();
        if (c == '[') return parse_array();
        if (c == '"') return Value(parse_string());
        if (c == 't') return parse_literal("true", Value(true));
        if (c == 'f') return parse_literal("false", Value(false));
        if (c == 'n') return parse_literal("null", Value(nullptr));
        if (c == '-' || std::isdigit(static_cast<unsigned char>(c))) return parse_number();
        throw std::runtime_error(std::string("Unexpected JSON token: ") + c);
    }

    Value parse_literal(const char* lit, Value val) {
        for (const char* p = lit; *p; ++p) {
            if (get() != *p) throw std::runtime_error(std::string("Expected literal ") + lit);
        }
        return val;
    }

    static void append_utf8(std::string& out, std::uint32_t cp) {
        if (cp <= 0x7F) {
            out.push_back(static_cast<char>(cp));
        } else if (cp <= 0x7FF) {
            out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp <= 0xFFFF) {
            out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else {
            out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        }
    }

    std::uint32_t parse_hex4() {
        std::uint32_t code = 0;
        for (int i = 0; i < 4; ++i) {
            const char h = get();
            code <<= 4;
            if (h >= '0' && h <= '9') code |= static_cast<std::uint32_t>(h - '0');
            else if (h >= 'a' && h <= 'f') code |= static_cast<std::uint32_t>(10 + h - 'a');
            else if (h >= 'A' && h <= 'F') code |= static_cast<std::uint32_t>(10 + h - 'A');
            else throw std::runtime_error("Invalid hex escape in JSON string");
        }
        return code;
    }

    std::string parse_string() {
        if (get() != '"') throw std::runtime_error("Expected '\"'");
        std::string out;
        while (true) {
            const char c = get();
            if (c == '"') break;
            if (c == '\\') {
                const char esc = get();
                switch (esc) {
                    case '"': out.push_back('"'); break;
                    case '\\': out.push_back('\\'); break;
                    case '/': out.push_back('/'); break;
                    case 'b': out.push_back('\b'); break;
                    case 'f': out.push_back('\f'); break;
                    case 'n': out.push_back('\n'); break;
                    case 'r': out.push_back('\r'); break;
                    case 't': out.push_back('\t'); break;
                    case 'u': {
                        std::uint32_t cp = parse_hex4();
                        if (cp >= 0xD800 && cp <= 0xDBFF) {
                            if (get() != '\\' || get() != 'u') throw std::runtime_error("Invalid UTF-16 surrogate");
                            const std::uint32_t low = parse_hex4();
                            if (low < 0xDC00 || low > 0xDFFF) throw std::runtime_error("Invalid UTF-16 low surrogate");
                            cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
                        }
                        append_utf8(out, cp);
                        break;
                    }
                    default: throw std::runtime_error("Invalid escape sequence in JSON string");
                }
            } else {
                out.push_back(c);
            }
        }
        return out;
    }

    Value parse_number() {
        const std::size_t start = pos_;
        bool is_float = false;
        if (peek() == '-') ++pos_;
        while (pos_ < src_.size() && std::isdigit(static_cast<unsigned char>(src_[pos_]))) ++pos_;
        if (pos_ < src_.size() && src_[pos_] == '.') {
            is_float = true;
            ++pos_;
            while (pos_ < src_.size() && std::isdigit(static_cast<unsigned char>(src_[pos_]))) ++pos_;
        }
        if (pos_ < src_.size() && (src_[pos_] == 'e' || src_[pos_] == 'E')) {
            is_float = true;
            ++pos_;
            if (pos_ < src_.size() && (src_[pos_] == '+' || src_[pos_] == '-')) ++pos_;
            while (pos_ < src_.size() && std::isdigit(static_cast<unsigned char>(src_[pos_]))) ++pos_;
        }
        const std::string token = src_.substr(start, pos_ - start);
        if (is_float) return Value(std::stod(token));
        return Value(static_cast<std::int64_t>(std::stoll(token)));
    }

    Value parse_array() {
        if (get() != '[') throw std::runtime_error("Expected '['");
        Array arr;
        skip_ws();
        if (peek() == ']') {
            ++pos_;
            return Value(std::move(arr));
        }
        while (true) {
            arr.push_back(parse_value());
            skip_ws();
            const char c = get();
            if (c == ']') break;
            if (c != ',') throw std::runtime_error("Expected ',' or ']' in array");
        }
        return Value(std::move(arr));
    }

    Value parse_object() {
        if (get() != '{') throw std::runtime_error("Expected '{'");
        Object obj;
        skip_ws();
        if (peek() == '}') {
            ++pos_;
            return Value(std::move(obj));
        }
        while (true) {
            skip_ws();
            std::string key = parse_string();
            skip_ws();
            if (get() != ':') throw std::runtime_error("Expected ':' in object");
            obj.emplace(std::move(key), parse_value());
            skip_ws();
            const char c = get();
            if (c == '}') break;
            if (c != ',') throw std::runtime_error("Expected ',' or '}' in object");
        }
        return Value(std::move(obj));
    }
};

inline Value parse(const std::string& src) { return Parser(src).parse(); }

inline void write_escaped_string(std::ostream& os, const std::string& s) {
    os << '"';
    for (unsigned char c : s) {
        switch (c) {
            case '"': os << "\\\""; break;
            case '\\': os << "\\\\"; break;
            case '\b': os << "\\b"; break;
            case '\f': os << "\\f"; break;
            case '\n': os << "\\n"; break;
            case '\r': os << "\\r"; break;
            case '\t': os << "\\t"; break;
            default:
                if (c < 0x20) {
                    os << "\\u" << std::hex << std::setw(4) << std::setfill('0') << static_cast<int>(c) << std::dec;
                } else {
                    os << static_cast<char>(c);
                }
        }
    }
    os << '"';
}

inline void dump_to(std::ostream& os, const Value& v, int indent = 2, int depth = 0) {
    if (v.is_null()) {
        os << "null";
    } else if (v.is_bool()) {
        os << (v.as_bool() ? "true" : "false");
    } else if (v.is_int()) {
        os << v.as_int();
    } else if (v.is_double()) {
        std::ostringstream oss;
        oss << std::setprecision(12) << v.as_double();
        os << oss.str();
    } else if (v.is_string()) {
        write_escaped_string(os, v.as_string());
    } else if (v.is_array()) {
        const auto& arr = v.as_array();
        if (arr.empty()) {
            os << "[]";
            return;
        }
        os << '[';
        for (std::size_t i = 0; i < arr.size(); ++i) {
            if (i > 0) os << ',';
            if (indent > 0) os << '\n' << std::string(static_cast<std::size_t>((depth + 1) * indent), ' ');
            dump_to(os, arr[i], indent, depth + 1);
        }
        if (indent > 0) os << '\n' << std::string(static_cast<std::size_t>(depth * indent), ' ');
        os << ']';
    } else if (v.is_object()) {
        const auto& obj = v.as_object();
        if (obj.empty()) {
            os << "{}";
            return;
        }
        os << '{';
        std::size_t i = 0;
        for (const auto& [k, val] : obj) {
            if (i++ > 0) os << ',';
            if (indent > 0) os << '\n' << std::string(static_cast<std::size_t>((depth + 1) * indent), ' ');
            write_escaped_string(os, k);
            os << (indent > 0 ? ": " : ":");
            dump_to(os, val, indent, depth + 1);
        }
        if (indent > 0) os << '\n' << std::string(static_cast<std::size_t>(depth * indent), ' ');
        os << '}';
    }
}

inline std::string dumps(const Value& v, int indent = 2) {
    std::ostringstream oss;
    dump_to(oss, v, indent, 0);
    return oss.str();
}

// Canonical PERA dataset serialization/deserialization (schema_version: "1.0").
struct CanonicalDataset {
    std::string schema_version = "1.0";
    std::string dataset_id = "pera_manual_session";
    std::string revision_id = "rev-1";
    std::string created_at = "2026-11-27T00:00:00-05:00";
    std::vector<NetworkNode> nodes;
    std::vector<NetworkEdge> edges;
    std::vector<std::vector<std::string>> forbidden_paths;
};

inline std::string get_str(const Object& obj, const std::string& key, const std::string& def = "") {
    auto it = obj.find(key);
    if (it == obj.end() || it->second.is_null()) return def;
    return it->second.as_string();
}

inline bool get_bool(const Object& obj, const std::string& key, bool def = false) {
    auto it = obj.find(key);
    if (it == obj.end() || it->second.is_null()) return def;
    return it->second.as_bool();
}

inline CanonicalDataset dataset_from_json(const Value& root) {
    if (!root.is_object()) throw std::runtime_error("Canonical dataset root must be an object");
    const auto& obj = root.as_object();
    CanonicalDataset ds;
    ds.schema_version = get_str(obj, "schema_version", "1.0");
    if (ds.schema_version != "1.0") {
        throw std::runtime_error("Unsupported schema_version: " + ds.schema_version);
    }
    ds.dataset_id = get_str(obj, "dataset_id", ds.dataset_id);
    ds.revision_id = get_str(obj, "revision_id", ds.revision_id);
    ds.created_at = get_str(obj, "created_at", ds.created_at);

    if (auto it = obj.find("nodes"); it != obj.end() && it->second.is_array()) {
        for (const auto& item : it->second.as_array()) {
            const auto& o = item.as_object();
            NetworkNode n;
            n.id = get_str(o, "id");
            n.name = get_str(o, "name", n.id);
            n.department = get_str(o, "department");
            n.divipola_code = get_str(o, "divipola_code");
            n.kind = get_str(o, "kind", "city");
            if (auto lo = o.find("lon"); lo != o.end() && lo->second.is_number()) n.lon = lo->second.as_double();
            if (auto la = o.find("lat"); la != o.end() && la->second.is_number()) n.lat = la->second.as_double();
            n.is_capital = get_bool(o, "is_capital", false);
            n.active = get_bool(o, "active", true);
            ds.nodes.push_back(std::move(n));
        }
    }

    if (auto it = obj.find("edges"); it != obj.end() && it->second.is_array()) {
        for (const auto& item : it->second.as_array()) {
            const auto& o = item.as_object();
            NetworkEdge e;
            e.id = get_str(o, "id");
            e.from = get_str(o, "from");
            e.to = get_str(o, "to");
            e.name = get_str(o, "name");
            e.corridor_code = get_str(o, "corridor_code");
            e.source = get_str(o, "source");
            e.distance_m = o.at("distance_m").as_int();
            if (auto d = o.find("duration_s"); d != o.end() && !d->second.is_null()) {
                e.duration_s = d->second.as_int();
            }
            e.toll_coverage = toll_coverage_from_string(get_str(o, "toll_coverage", "unknown"));
            e.unsupported_cost_rule = get_bool(o, "unsupported_cost_rule", false);
            e.unsupported_rule_note = get_str(o, "unsupported_rule_note");
            e.active = get_bool(o, "active", true);
            if (auto ts = o.find("tolls"); ts != o.end() && ts->second.is_array()) {
                for (const auto& titem : ts->second.as_array()) {
                    const auto& to = titem.as_object();
                    TollCharge tc;
                    tc.passage_id = get_str(to, "passage_id");
                    tc.station_id = get_str(to, "station_id");
                    tc.name = get_str(to, "name");
                    tc.source = get_str(to, "source");
                    tc.active = get_bool(to, "active", true);
                    if (auto tf = to.find("tariffs_cop_cent"); tf != to.end() && tf->second.is_object()) {
                        for (const auto& [cat, val] : tf->second.as_object()) {
                            if (!val.is_null()) tc.tariffs_cop_cent[cat] = val.as_int();
                        }
                    }
                    e.tolls.push_back(std::move(tc));
                }
            }
            ds.edges.push_back(std::move(e));
        }
    }

    if (auto it = obj.find("forbidden_paths"); it != obj.end() && it->second.is_array()) {
        for (const auto& p : it->second.as_array()) {
            std::vector<std::string> seq;
            for (const auto& eid : p.as_array()) seq.push_back(eid.as_string());
            ds.forbidden_paths.push_back(std::move(seq));
        }
    }
    return ds;
}

inline Value dataset_to_json(const CanonicalDataset& ds) {
    Object root;
    root["schema_version"] = ds.schema_version;
    root["dataset_id"] = ds.dataset_id;
    root["revision_id"] = ds.revision_id;
    root["created_at"] = ds.created_at;

    Array nodes_arr;
    for (const auto& n : ds.nodes) {
        Object o;
        o["id"] = n.id;
        o["name"] = n.name;
        o["department"] = n.department;
        o["divipola_code"] = n.divipola_code;
        o["kind"] = n.kind;
        o["lon"] = n.lon;
        o["lat"] = n.lat;
        o["is_capital"] = n.is_capital;
        o["active"] = n.active;
        nodes_arr.emplace_back(std::move(o));
    }
    root["nodes"] = std::move(nodes_arr);

    Array edges_arr;
    for (const auto& e : ds.edges) {
        Object o;
        o["id"] = e.id;
        o["from"] = e.from;
        o["to"] = e.to;
        o["name"] = e.name;
        o["corridor_code"] = e.corridor_code;
        o["source"] = e.source;
        o["distance_m"] = e.distance_m;
        o["duration_s"] = e.duration_s.has_value() ? Value(*e.duration_s) : Value(nullptr);
        o["toll_coverage"] = to_string(e.toll_coverage);
        o["unsupported_cost_rule"] = e.unsupported_cost_rule;
        o["unsupported_rule_note"] = e.unsupported_rule_note;
        o["active"] = e.active;
        Array tolls_arr;
        for (const auto& t : e.tolls) {
            Object to;
            to["passage_id"] = t.passage_id;
            to["station_id"] = t.station_id;
            to["name"] = t.name;
            to["source"] = t.source;
            to["active"] = t.active;
            Object tmap;
            for (const auto& [cat, amt] : t.tariffs_cop_cent) {
                tmap[cat] = amt;
            }
            to["tariffs_cop_cent"] = std::move(tmap);
            tolls_arr.emplace_back(std::move(to));
        }
        o["tolls"] = std::move(tolls_arr);
        edges_arr.emplace_back(std::move(o));
    }
    root["edges"] = std::move(edges_arr);

    Array fp_arr;
    for (const auto& p : ds.forbidden_paths) {
        Array seq;
        for (const auto& id : p) seq.emplace_back(id);
        fp_arr.emplace_back(std::move(seq));
    }
    root["forbidden_paths"] = std::move(fp_arr);

    return Value(std::move(root));
}

inline CanonicalDataset load_dataset_file(const std::string& path) {
    std::ifstream ifs(path, std::ios::binary);
    if (!ifs) throw std::runtime_error("Cannot open dataset file: " + path);
    std::ostringstream oss;
    oss << ifs.rdbuf();
    return dataset_from_json(parse(oss.str()));
}

inline void save_dataset_file(const std::string& path, const CanonicalDataset& ds) {
    // Validate structurally via NetworkGraph before persisting (R02 / R09).
    NetworkGraph validator(ds.nodes, ds.edges, ds.forbidden_paths);
    (void)validator;
    std::ofstream ofs(path, std::ios::binary | std::ios::trunc);
    if (!ofs) throw std::runtime_error("Cannot write dataset file: " + path);
    ofs << dumps(dataset_to_json(ds), 2) << "\n";
}

}  // namespace pera::json
