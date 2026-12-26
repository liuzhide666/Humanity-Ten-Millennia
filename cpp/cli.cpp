#include "probe.hpp"

#include <cstdio>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <string_view>

int main(int argc, char **argv) {
    try {
        if (argc != 4 || std::string_view(argv[1]) != "--probe") throw std::runtime_error("usage: civ-probe --probe INPUT OUTPUT");
        const auto size = std::filesystem::file_size(argv[2]);
        if (size > htm::max_probe_bytes) throw std::runtime_error("probe too large");
        std::ifstream source(argv[2], std::ios::binary);
        std::vector<std::uint8_t> input(static_cast<std::size_t>(size));
        if (!source.read(reinterpret_cast<char *>(input.data()), static_cast<std::streamsize>(size)) ||
            source.peek() != std::char_traits<char>::eof()) throw std::runtime_error("cannot read exact input");
        const auto result = htm::evaluate_probe(input);
        std::FILE *output = std::fopen(argv[3], "wbx");
        if (!output) throw std::runtime_error("cannot create a new output file");
        const auto written = std::fwrite(result.data(), 1, result.size(), output);
        const auto closed = std::fclose(output);
        if (written != result.size() || closed != 0) throw std::runtime_error("cannot write result");
    } catch (const std::exception &error) {
        std::cerr << "probe: " << error.what() << '\n';
        return 2;
    }
}
