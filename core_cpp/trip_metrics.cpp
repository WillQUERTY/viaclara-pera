#include "fuel_cost.h"
#include <cmath>
#include <optional>
#include <vector>
#include <pybind11/pybind11.h>
#include <pybind11/stl.h>

namespace py = pybind11;

py::dict estimate(const std::vector<std::int64_t>& lengths, std::int64_t tolls,
                  double reference_m, double reference_seconds,
                  std::optional<int> efficiency, std::optional<int> price) {
    if (!(reference_m > 0 && reference_seconds > 0) || efficiency.has_value() != price.has_value())
        throw std::invalid_argument("Invalid trip profile");
    std::int64_t distance = 0, fuel = 0;
    for (auto metres : lengths) {
        distance += metres;
        if (efficiency) fuel += fuel_cost_cent(metres, *efficiency, *price);
    }
    py::dict result;
    result["duration_s"] = std::llround(distance * reference_seconds / reference_m);
    result["model_kmh"] = reference_m * 3.6 / reference_seconds;
    if (efficiency) {
        result["litres"] = static_cast<double>(distance) / *efficiency;
        result["fuel_cent"] = fuel;
        result["total_cent"] = fuel + tolls;
    }
    return result;
}

PYBIND11_MODULE(pera_trip, m) {
    m.def("estimate", &estimate);
}
