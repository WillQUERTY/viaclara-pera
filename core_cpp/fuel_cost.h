#pragma once
#include <cstdint>
#include <stdexcept>

inline std::int64_t fuel_cost_cent(std::int64_t distance_m,
                           std::int64_t efficiency_m_per_l,
                           std::int64_t price_cent_per_l) {
    if (distance_m < 0 || distance_m > 5'000'000 ||
        efficiency_m_per_l < 100 || efficiency_m_per_l > 1'000'000 ||
        price_cent_per_l < 1 || price_cent_per_l > 10'000'000) {
        throw std::invalid_argument("Numeric contract bounds exceeded");
    }
    // Bounds prove numerator <= 5e13, well within signed int64.
    const auto numerator = distance_m * price_cent_per_l;
    const auto quotient = numerator / efficiency_m_per_l;
    const auto remainder = numerator % efficiency_m_per_l;
    return quotient + (2 * remainder >= efficiency_m_per_l ? 1 : 0);
}
