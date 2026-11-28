#include "../../core_cpp/fuel_cost.h"
#include <pybind11/pybind11.h>

PYBIND11_MODULE(pera_numeric_probe, m) {
    m.doc() = "PERA exact numeric contract probe; no graph implementation";
    m.def("fuel_cost_cent", &fuel_cost_cent,
          pybind11::arg("distance_m"), pybind11::arg("efficiency_m_per_l"),
          pybind11::arg("price_cent_per_l"));
}
