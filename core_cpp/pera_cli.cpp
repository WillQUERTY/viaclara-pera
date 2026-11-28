#include "json_io.h"
#include "network_engine.h"

#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

using namespace pera;

namespace {

std::string format_cop(std::int64_t cents) {
    const bool neg = cents < 0;
    const std::int64_t abs_c = neg ? -cents : cents;
    const std::int64_t pesos = abs_c / 100;
    const std::int64_t rem = abs_c % 100;
    std::string p = std::to_string(pesos);
    std::string grouped;
    for (std::size_t i = 0; i < p.size(); ++i) {
        if (i > 0 && (p.size() - i) % 3 == 0) grouped.push_back('.');
        grouped.push_back(p[i]);
    }
    std::ostringstream oss;
    oss << (neg ? "-$ " : "$ ") << grouped;
    if (rem != 0) {
        oss << ',' << std::setw(2) << std::setfill('0') << rem;
    }
    return oss.str();
}

std::string format_duration(std::int64_t seconds) {
    const auto mins = (seconds + 30) / 60;
    const auto h = mins / 60;
    const auto m = mins % 60;
    return std::to_string(h) + " h " + std::to_string(m) + " min";
}

std::int64_t parse_scaled_decimal(const std::string& raw, int scale_digits) {
    std::string s;
    for (char c : raw) {
        if (!std::isspace(static_cast<unsigned char>(c))) {
            s.push_back(c == ',' ? '.' : c);
        }
    }
    if (s.empty()) throw std::invalid_argument("Valor numérico vacío");
    const auto dot = s.find('.');
    std::string whole = (dot == std::string::npos) ? s : s.substr(0, dot);
    std::string frac = (dot == std::string::npos) ? "" : s.substr(dot + 1);
    if (frac.find('.') != std::string::npos || whole.empty() || static_cast<int>(frac.size()) > scale_digits) {
        throw std::invalid_argument("Formato decimal inválido: " + raw);
    }
    for (char c : whole) if (!std::isdigit(static_cast<unsigned char>(c))) throw std::invalid_argument("Número inválido");
    for (char c : frac) if (!std::isdigit(static_cast<unsigned char>(c))) throw std::invalid_argument("Número inválido");
    while (static_cast<int>(frac.size()) < scale_digits) frac.push_back('0');
    return std::stoll(whole + frac);
}

void print_summary(const NetworkGraph& g, const std::string& category) {
    const auto s = g.summary(category);
    std::cout << "\n================ PERA · RESUMEN DESCRIPTIVO (C++) ================\n";
    std::cout << "Nodos totales / activos         : " << s.total_nodes << " / " << s.active_nodes << "\n";
    std::cout << "Capitales totales / activas     : " << s.total_capitals << " / " << s.active_capitals
              << " (conectadas por vía: " << s.road_connected_capitals << ")\n";
    std::cout << "Aristas totales / activas       : " << s.total_edges << " / " << s.active_edges << "\n";
    std::cout << "Tramos con tiempo / sin tiempo  : " << s.timed_edges << " / " << s.excluded_null_durations << "\n";
    std::cout << "Tramos con cobertura peaje ok   : " << s.verified_toll_edges << "\n";
    std::cout << "Pasos de peaje / estaciones     : " << s.total_toll_passages << " / " << s.unique_toll_stations << "\n";
    std::cout << "Componentes conexas (activas)   : " << s.weakly_connected_components << "\n";
    if (s.min_edge_distance_m.has_value()) {
        std::cout << std::fixed << std::setprecision(2);
        std::cout << "Distancia por tramo (km)        : min=" << (*s.min_edge_distance_m / 1000.0)
                  << " | media=" << (*s.mean_edge_distance_m / 1000.0)
                  << " | mediana=" << (*s.median_edge_distance_m / 1000.0)
                  << " | max=" << (*s.max_edge_distance_m / 1000.0) << "\n";
    } else {
        std::cout << "Distancia por tramo (km)        : sin tramos activos\n";
    }
    if (s.min_toll_cent.has_value()) {
        std::cout << "Tarifa peaje Cat. " << category << " (COP)      : min=" << format_cop(*s.min_toll_cent)
                  << " | media=" << format_cop(static_cast<std::int64_t>(std::llround(*s.mean_toll_cent)))
                  << " | mediana=" << format_cop(static_cast<std::int64_t>(std::llround(*s.median_toll_cent)))
                  << " | max=" << format_cop(*s.max_toll_cent)
                  << " (excluidos null: " << s.excluded_null_tolls << ")\n";
    } else {
        std::cout << "Tarifa peaje Cat. " << category << " (COP)      : sin tarifas registradas\n";
    }
    std::cout << "==================================================================\n";
}

void print_comparison(const std::vector<RouteResult>& results) {
    std::cout << "\n--- Comparación multi-criterio (motor C++) ---\n";
    for (const auto& r : results) {
        std::cout << "\n[" << to_string(r.criterion) << "] estado=" << to_string(r.status)
                  << " | estados_evaluados=" << r.settled_states << "\n";
        if (!r.message.empty()) std::cout << "  Nota: " << r.message << "\n";
        if (r.status == RouteStatus::Ok || r.status == RouteStatus::Partial) {
            std::cout << std::fixed << std::setprecision(2);
            std::cout << "  Distancia   : " << (r.distance_m / 1000.0) << " km (" << r.distance_m << " m)\n";
            std::cout << "  Tiempo      : " << (r.duration_s ? format_duration(*r.duration_s) : "desconocido") << "\n";
            std::cout << "  Combustible : "
                      << (r.fuel_liters ? (std::to_string(*r.fuel_liters).substr(0, 6) + " L") : "N/A")
                      << " · " << (r.fuel_cost_cent ? format_cop(*r.fuel_cost_cent) : "N/A") << "\n";
            std::cout << "  Peajes      : " << (r.toll_cost_cent ? format_cop(*r.toll_cost_cent) : "desconocido")
                      << " (" << r.charged_tolls.size() << " cobros)\n";
            std::cout << "  Costo total : " << (r.total_cost_cent ? format_cop(*r.total_cost_cent) : "desconocido") << "\n";
            std::cout << "  Nodos       : ";
            for (std::size_t i = 0; i < r.node_ids.size(); ++i) {
                if (i > 0) std::cout << " -> ";
                std::cout << r.node_ids[i];
            }
            std::cout << "\n";
            if (!r.charged_tolls.empty()) {
                std::cout << "  Detalle peajes:\n";
                for (std::size_t i = 0; i < r.charged_tolls.size(); ++i) {
                    const auto& t = r.charged_tolls[i];
                    std::cout << "    " << (i + 1) << ". " << t.name << " (" << t.station_id << ") = "
                              << format_cop(t.amount_cop_cent) << "\n";
                }
            }
        }
        for (const auto& w : r.warnings) {
            std::cout << "  [Aviso] " << w << "\n";
        }
    }
}

json::Value route_to_json(const RouteResult& r) {
    json::Object o;
    o["criterion"] = to_string(r.criterion);
    o["status"] = to_string(r.status);
    o["message"] = r.message;
    o["distance_m"] = r.distance_m;
    o["duration_s"] = r.duration_s ? json::Value(*r.duration_s) : json::Value(nullptr);
    o["fuel_liters"] = r.fuel_liters ? json::Value(*r.fuel_liters) : json::Value(nullptr);
    o["fuel_cost_cent"] = r.fuel_cost_cent ? json::Value(*r.fuel_cost_cent) : json::Value(nullptr);
    o["toll_cost_cent"] = r.toll_cost_cent ? json::Value(*r.toll_cost_cent) : json::Value(nullptr);
    o["total_cost_cent"] = r.total_cost_cent ? json::Value(*r.total_cost_cent) : json::Value(nullptr);
    o["settled_states"] = static_cast<std::int64_t>(r.settled_states);
    json::Array nodes, edges, tolls, warns;
    for (const auto& x : r.node_ids) nodes.emplace_back(x);
    for (const auto& x : r.edge_ids) edges.emplace_back(x);
    for (const auto& t : r.charged_tolls) {
        json::Object to;
        to["passage_id"] = t.passage_id;
        to["station_id"] = t.station_id;
        to["name"] = t.name;
        to["edge_id"] = t.edge_id;
        to["amount_cop_cent"] = t.amount_cop_cent;
        tolls.emplace_back(std::move(to));
    }
    for (const auto& w : r.warnings) warns.emplace_back(w);
    o["node_ids"] = std::move(nodes);
    o["edge_ids"] = std::move(edges);
    o["charged_tolls"] = std::move(tolls);
    o["warnings"] = std::move(warns);
    return json::Value(std::move(o));
}

std::string prompt_line(const std::string& label) {
    std::cout << label;
    std::string line;
    std::getline(std::cin, line);
    return line;
}

void interactive_loop(json::CanonicalDataset& ds) {
    while (true) {
        std::cout << "\n================ PERA · CONSOLA C++ ================\n"
                  << "1. Ver resumen descriptivo de la red\n"
                  << "2. Listar ciudades / nodos\n"
                  << "3. Calcular y comparar rutas (5 criterios)\n"
                  << "4. Agregar ciudad / nodo\n"
                  << "5. Agregar tramo / ruta dirigida (con peaje opcional)\n"
                  << "6. Desactivar / reactivar ciudad o tramo\n"
                  << "7. Editar tarifa de peaje o distancia de tramo\n"
                  << "8. Eliminar ciudad o tramo (protegido)\n"
                  << "9. Guardar red en archivo JSON\n"
                  << "10. Cargar otro archivo JSON / Reiniciar vacío\n"
                  << "0. Salir\n"
                  << "Opción: ";
        std::string choice;
        if (!std::getline(std::cin, choice)) break;
        try {
            if (choice == "0") break;
            if (choice == "1") {
                NetworkGraph g(ds.nodes, ds.edges, ds.forbidden_paths);
                print_summary(g, "I");
            } else if (choice == "2") {
                std::cout << "\nID | Nombre | Depto | Capital | Activo\n";
                for (const auto& n : ds.nodes) {
                    std::cout << n.id << " | " << n.name << " | " << n.department
                              << " | " << (n.is_capital ? "Sí" : "No")
                              << " | " << (n.active ? "Sí" : "No") << "\n";
                }
            } else if (choice == "3") {
                NetworkGraph g(ds.nodes, ds.edges, ds.forbidden_paths);
                const auto o = prompt_line("ID origen: ");
                const auto d = prompt_line("ID destino: ");
                const auto eff_s = prompt_line("Rendimiento (km/L, ej. 12.5): ");
                const auto price_s = prompt_line("Precio combustible (COP/L, ej. 4000): ");
                auto cat = prompt_line("Categoría de peaje (enter para I): ");
                if (cat.empty()) cat = "I";
                VehicleProfile prof{parse_scaled_decimal(eff_s, 3), parse_scaled_decimal(price_s, 2), cat};
                print_comparison(g.compare_all(o, d, prof));
            } else if (choice == "4") {
                NetworkNode n;
                n.id = prompt_line("ID único del nodo (ej. valledupar): ");
                n.name = prompt_line("Nombre: ");
                n.department = prompt_line("Departamento: ");
                n.divipola_code = prompt_line("Código DIVIPOLA (opcional): ");
                n.lon = std::stod(prompt_line("Longitud (ej. -73.2532): "));
                n.lat = std::stod(prompt_line("Latitud (ej. 10.4631): "));
                n.is_capital = (prompt_line("¿Es capital? (s/n): ") == "s");
                n.active = true;
                auto candidate = ds;
                candidate.nodes.push_back(n);
                NetworkGraph validator(candidate.nodes, candidate.edges, candidate.forbidden_paths);
                (void)validator;
                ds = std::move(candidate);
                std::cout << "Nodo agregado correctamente.\n";
            } else if (choice == "5") {
                NetworkEdge e;
                e.id = prompt_line("ID único de arista (ej. val_bar_1): ");
                e.from = prompt_line("ID nodo origen: ");
                e.to = prompt_line("ID nodo destino: ");
                e.name = prompt_line("Nombre del corredor: ");
                e.distance_m = std::stoll(prompt_line("Distancia en metros (>0): "));
                const auto dur_s = prompt_line("Duración en segundos (enter si desconocida): ");
                if (!dur_s.empty()) e.duration_s = std::stoll(dur_s);
                e.source = "manual_cli";
                e.toll_coverage = TollCoverage::Verified;
                if (prompt_line("¿Tiene peaje en este tramo? (s/n): ") == "s") {
                    TollCharge t;
                    t.passage_id = e.id + "_p1";
                    t.station_id = prompt_line("ID estación de peaje: ");
                    t.name = prompt_line("Nombre del peaje: ");
                    t.tariffs_cop_cent["I"] = parse_scaled_decimal(prompt_line("Tarifa Cat I (COP): "), 2);
                    t.source = "manual_cli";
                    e.tolls.push_back(std::move(t));
                }
                auto candidate = ds;
                candidate.edges.push_back(e);
                NetworkGraph validator(candidate.nodes, candidate.edges, candidate.forbidden_paths);
                (void)validator;
                ds = std::move(candidate);
                std::cout << "Tramo agregado correctamente.\n";
            } else if (choice == "6") {
                const auto target = prompt_line("Tipo (n=nodo, e=arista): ");
                const auto id = prompt_line("ID a alternar activo/inactivo: ");
                bool found = false;
                if (target == "n") {
                    for (auto& n : ds.nodes) if (n.id == id) { n.active = !n.active; found = true; std::cout << "Nuevo estado activo=" << n.active << "\n"; }
                } else if (target == "e") {
                    for (auto& e : ds.edges) if (e.id == id) { e.active = !e.active; found = true; std::cout << "Nuevo estado activo=" << e.active << "\n"; }
                }
                if (!found) std::cout << "No encontrado.\n";
            } else if (choice == "7") {
                const auto eid = prompt_line("ID de arista a modificar: ");
                bool found = false;
                for (auto& e : ds.edges) {
                    if (e.id == eid) {
                        found = true;
                        const auto nd = prompt_line("Nueva distancia en metros (enter para conservar " + std::to_string(e.distance_m) + "): ");
                        if (!nd.empty()) e.distance_m = std::stoll(nd);
                        if (!e.tolls.empty()) {
                            const auto nt = prompt_line("Nueva tarifa Cat I del primer peaje en COP (enter para omitir): ");
                            if (!nt.empty()) e.tolls[0].tariffs_cop_cent["I"] = parse_scaled_decimal(nt, 2);
                        }
                        NetworkGraph validator(ds.nodes, ds.edges, ds.forbidden_paths);
                        (void)validator;
                        std::cout << "Arista actualizada.\n";
                    }
                }
                if (!found) std::cout << "Arista no encontrada.\n";
            } else if (choice == "8") {
                const auto target = prompt_line("Tipo a eliminar (n=nodo, e=arista): ");
                const auto id = prompt_line("ID: ");
                if (target == "n") {
                    bool referenced = false;
                    for (const auto& e : ds.edges) if (e.from == id || e.to == id) referenced = true;
                    if (referenced) {
                        std::cout << "Bloqueado (R18): el nodo está referenciado por aristas. Desactívelo o elimine sus aristas primero.\n";
                    } else {
                        std::erase_if(ds.nodes, [&](const NetworkNode& n) { return n.id == id; });
                        std::cout << "Nodo eliminado.\n";
                    }
                } else if (target == "e") {
                    std::erase_if(ds.edges, [&](const NetworkEdge& e) { return e.id == id; });
                    std::cout << "Arista eliminada.\n";
                }
            } else if (choice == "9") {
                const auto path = prompt_line("Ruta de archivo JSON destino: ");
                json::save_dataset_file(path, ds);
                std::cout << "Guardado exitosamente en " << path << "\n";
            } else if (choice == "10") {
                const auto mode = prompt_line("1=Cargar JSON, 2=Iniciar vacío: ");
                if (mode == "1") {
                    ds = json::load_dataset_file(prompt_line("Ruta del archivo JSON: "));
                    std::cout << "Dataset cargado (" << ds.nodes.size() << " nodos, " << ds.edges.size() << " aristas).\n";
                } else if (mode == "2") {
                    ds = json::CanonicalDataset{};
                    std::cout << "Sesión reiniciada vacía (sin datos precargados).\n";
                }
            }
        } catch (const std::exception& ex) {
            std::cout << "[Error] " << ex.what() << "\n";
        }
    }
}

}  // namespace

int main(int argc, char** argv) {
    try {
        std::string load_path;
        bool start_empty = false;
        bool run_summary = false;
        bool output_json = false;
        std::string route_origin, route_dest;
        std::string eff_str = "12.5";
        std::string price_str = "4000";
        std::string category = "I";

        for (int i = 1; i < argc; ++i) {
            const std::string arg = argv[i];
            if (arg == "--load" && i + 1 < argc) load_path = argv[++i];
            else if (arg == "--empty") start_empty = true;
            else if (arg == "--summary") run_summary = true;
            else if (arg == "--json") output_json = true;
            else if (arg == "--route" && i + 2 < argc) {
                route_origin = argv[++i];
                route_dest = argv[++i];
            } else if (arg == "--eff" && i + 1 < argc) eff_str = argv[++i];
            else if (arg == "--price" && i + 1 < argc) price_str = argv[++i];
            else if (arg == "--cat" && i + 1 < argc) category = argv[++i];
        }

        json::CanonicalDataset ds;
        if (!load_path.empty()) {
            ds = json::load_dataset_file(load_path);
        } else if (start_empty) {
            ds = json::CanonicalDataset{};
        } else if (!run_summary && route_origin.empty()) {
            std::cout << "PERA · Programa Estadístico de Rutas de Automóviles (Consola C++)\n";
            std::cout << "Seleccione modo de inicio:\n"
                      << "  1. Cargar archivo JSON de red\n"
                      << "  2. Ejecutar sin datos (sesión vacía)\n"
                      << "Opción: ";
            std::string opt;
            std::getline(std::cin, opt);
            if (opt == "1") {
                const auto path = prompt_line("Ruta del archivo JSON: ");
                ds = json::load_dataset_file(path);
                std::cout << "Cargado: " << ds.nodes.size() << " nodos, " << ds.edges.size() << " aristas.\n";
            } else {
                std::cout << "Sesión iniciada vacía.\n";
            }
        }

        if (run_summary || !route_origin.empty()) {
            NetworkGraph g(ds.nodes, ds.edges, ds.forbidden_paths);
            if (run_summary) {
                if (output_json) {
                    const auto s = g.summary(category);
                    json::Object o;
                    o["total_nodes"] = static_cast<std::int64_t>(s.total_nodes);
                    o["active_nodes"] = static_cast<std::int64_t>(s.active_nodes);
                    o["total_capitals"] = static_cast<std::int64_t>(s.total_capitals);
                    o["road_connected_capitals"] = static_cast<std::int64_t>(s.road_connected_capitals);
                    o["total_edges"] = static_cast<std::int64_t>(s.total_edges);
                    o["active_edges"] = static_cast<std::int64_t>(s.active_edges);
                    o["unique_toll_stations"] = static_cast<std::int64_t>(s.unique_toll_stations);
                    o["weakly_connected_components"] = static_cast<std::int64_t>(s.weakly_connected_components);
                    std::cout << json::dumps(json::Value(std::move(o))) << "\n";
                } else {
                    print_summary(g, category);
                }
            }
            if (!route_origin.empty()) {
                VehicleProfile prof{parse_scaled_decimal(eff_str, 3), parse_scaled_decimal(price_str, 2), category};
                const auto cmp = g.compare_all(route_origin, route_dest, prof);
                if (output_json) {
                    json::Array arr;
                    for (const auto& r : cmp) arr.push_back(route_to_json(r));
                    std::cout << json::dumps(json::Value(std::move(arr))) << "\n";
                } else {
                    print_comparison(cmp);
                }
            }
            return 0;
        }

        interactive_loop(ds);
        return 0;
    } catch (const std::exception& ex) {
        std::cerr << "Error fatal en pera_cli: " << ex.what() << "\n";
        return 1;
    }
}
