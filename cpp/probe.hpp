#pragma once

#include <cstdint>
#include <span>
#include <vector>

namespace htm {
inline constexpr std::size_t max_probe_bytes = (807 + 4 * 1024) * 8;
std::vector<std::uint8_t> evaluate_probe(std::span<const std::uint8_t> input);
}
