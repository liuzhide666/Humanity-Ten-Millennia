#include "probe.hpp"

#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <limits>
#include <stdexcept>
#include <unordered_set>

namespace {
using Word = std::uint64_t;
using Wide = unsigned __int128;
constexpr std::size_t slots = 400;
constexpr Word max_account = std::numeric_limits<std::int64_t>::max();
constexpr Word input_magic = 0x31424f52504d5448;
constexpr Word output_magic = 0x31305345524d5448;

class Reader {
public:
    explicit Reader(std::span<const std::uint8_t> input) : data(input) {
        if (input.size() > htm::max_probe_bytes) throw std::runtime_error("probe too large");
    }

    Word word() {
        if (data.size() < 8) throw std::runtime_error("truncated word");
        Word value = 0;
        for (std::size_t i = 0; i < 8; ++i) value |= Word{data[i]} << (8 * i);
        data = data.subspan(8);
        return value;
    }

    Word account() {
        const Word value = word();
        if (value > max_account) throw std::runtime_error("invalid i64 account");
        return value;
    }

    bool empty() const { return data.empty(); }

private:
    std::span<const std::uint8_t> data;
};

constexpr Wide join(Word upper, Word lower) {
    return (static_cast<Wide>(upper) << 64) | lower;
}

class Pcg64 {
public:
    explicit Pcg64(Wide entropy) {
        // NumPy 2.1.3 SeedSequence, default 4-word pool, single 128-bit entropy integer.
        // For this input type the pool receives at most four little-endian entropy words.
        std::array<std::uint32_t, 4> pool{};
        std::uint32_t key = 0x43b0d7e5;
        auto hash_mix = [&key](std::uint32_t value) {
            value ^= key;
            key *= 0x931e8875u;
            value *= key;
            return value ^ (value >> 16);
        };
        for (auto &value : pool) {
            value = hash_mix(static_cast<std::uint32_t>(entropy));
            entropy >>= 32;
        }
        for (std::size_t source = 0; source < pool.size(); ++source) {
            for (std::size_t dest = 0; dest < pool.size(); ++dest) {
                if (source == dest) continue;
                const std::uint32_t value = 0xca01f9ddu * pool[dest] - 0x4973f715u * hash_mix(pool[source]);
                pool[dest] = value ^ (value >> 16);
            }
        }
        key = 0x8b51f9dd;
        std::array<Word, 4> packed{};
        for (std::size_t i = 0; i < 8; ++i) {
            std::uint32_t data = pool[i % pool.size()] ^ key;
            key *= 0x58f38dedu;
            data *= key;
            packed[i / 2] |= Word{data ^ (data >> 16)} << (32 * (i % 2));
        }
        increment = (join(packed[2], packed[3]) << 1) | 1;
        state = increment + join(packed[0], packed[1]);
        advance();
    }

    Word raw() {
        advance();
        const Word upper = static_cast<Word>(state >> 64);
        return std::rotr(upper ^ static_cast<Word>(state), static_cast<int>(upper >> 58));
    }

    Word small_poisson(double rate) {
        if (rate == 0.0) return 0;
        const double limit = std::exp(-rate);
        Word count = 0;
        double product = 1.0;
        do {
            product *= static_cast<double>(raw() >> 11) * 0x1.0p-53;
            if (product <= limit) return count;
            ++count;
        } while (true);
    }

    Wide state = 0;
    Wide increment = 0;

private:
    void advance() {
        constexpr Wide multiplier = join(2549297995355413924ULL, 4865540595714422341ULL);
        state = state * multiplier + increment;
    }
};

struct Order {
    Word requested;
    Wide tie;
    Wide remainder = 0;
    Word granted = 0;
};

std::vector<Word> apportion(Reader &r) {
    const auto count = r.word();
    const auto available = r.account();
    if (count > 1024) throw std::runtime_error("too many orders");
    std::unordered_set<Word> ids;
    std::vector<Order> orders;
    Wide total = 0;
    for (Word i = 0; i < count; ++i) {
        const auto id = r.word();
        if (!ids.insert(id).second) throw std::runtime_error("duplicate order id");
        const auto requested = r.account();
        const auto upper = r.word();
        const auto lower = r.word();
        orders.push_back({requested, join(upper, lower)});
        total += requested;
    }
    const Wide target = std::min(total, static_cast<Wide>(available));
    Word left = static_cast<Word>(target);
    std::vector<std::size_t> priority;
    for (std::size_t i = 0; target != 0 && i < orders.size(); ++i) {
        auto &order = orders[i];
        const Wide scaled = order.requested * target;
        order.granted = static_cast<Word>(scaled / total);
        order.remainder = scaled % total;
        left -= order.granted;
        priority.push_back(i);
    }
    std::stable_sort(priority.begin(), priority.end(), [&](std::size_t a, std::size_t b) {
        if (orders[a].remainder != orders[b].remainder) return orders[a].remainder > orders[b].remainder;
        return orders[a].tie < orders[b].tie;
    });
    for (std::size_t i = 0; i < left; ++i) ++orders[priority.at(i)].granted;
    std::vector<Word> result;
    for (auto order : orders) result.push_back(order.granted);
    return result;
}

void append(std::vector<std::uint8_t> &out, Word value) {
    for (std::size_t i = 0; i < 8; ++i) out.push_back(static_cast<std::uint8_t>(value >> (8 * i)));
}

void append_wide(std::vector<std::uint8_t> &out, Wide value) {
    append(out, static_cast<Word>(value));
    append(out, static_cast<Word>(value >> 64));
}
}

std::vector<std::uint8_t> htm::evaluate_probe(std::span<const std::uint8_t> input) {
    Reader reader(input);
    if (reader.word() != input_magic) throw std::runtime_error("invalid probe magic");
    const auto seed_low = reader.word();
    const auto seed_high = reader.word();
    const auto rate = std::bit_cast<double>(reader.word());
    if (!(rate >= 0.0 && rate < 10.0)) throw std::runtime_error("rate outside probe range");

    std::array<Word, slots> cohorts{};
    Wide initial_pop = 0;
    for (auto &cohort : cohorts) {
        cohort = reader.account();
        initial_pop += cohort;
    }
    if (initial_pop > max_account) throw std::runtime_error("population overflow");
    Wide survivors = 0;
    for (auto &cohort : cohorts) {
        const auto mortality = reader.account();
        if (mortality > cohort) throw std::runtime_error("deaths exceed cohort");
        cohort -= mortality;
        survivors += cohort;
    }
    const auto births = reader.account();
    if ((initial_pop == 0 && births != 0) || survivors + births > max_account) throw std::runtime_error("invalid births");
    const auto allocations = apportion(reader);
    if (!reader.empty()) throw std::runtime_error("trailing probe data");

    Pcg64 rng(join(seed_high, seed_low));
    std::vector<std::uint8_t> result;
    result.reserve((417 + allocations.size()) * 8);
    append(result, output_magic);
    append_wide(result, rng.state);
    append_wide(result, rng.increment);
    for (int i = 0; i < 8; ++i) append(result, rng.raw());
    append(result, rng.small_poisson(rate));
    append_wide(result, rng.state);
    append(result, births);
    for (std::size_t i = 0; i < slots - 2; ++i) append(result, cohorts[i]);
    append(result, cohorts[398] + cohorts[399]);
    append(result, static_cast<Word>(survivors + births));
    for (auto allocation : allocations) append(result, allocation);
    return result;
}
