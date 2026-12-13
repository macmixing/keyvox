// Every qualifying prefix has one node, regardless of its number of readings.
// During construction the children interval is a range of sorted word suffixes.
#pragma once
#include <algorithm>
#include <cstdint>
#include <iostream>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

struct Word {
    uint32_t identity, contraction;
    std::vector<std::string> phones;
};

struct Span {
    uint32_t parent, word, first, begin, end, count, shape;
};

struct SpanTrie {
    std::vector<Word> words{1};
    std::vector<Span> nodes;

    void build(std::istream& input, std::istream& tokens, unsigned floor) {
        size_t n;
        input >> n;
        std::string line;
        getline(input, line);
        for (size_t i = 0; i < n; ++i) {
            getline(input, line);
            std::istringstream fields(line);
            Word w{};
            fields >> w.identity >> w.contraction;
            std::string variant;
            while (fields >> variant) w.phones.push_back(variant);
            if (w.phones.empty()) throw std::runtime_error("Empty reading");
            words.push_back(std::move(w));
        }
        std::vector<uint32_t> text, suffixes;
        uint32_t id;
        while (tokens >> id) {
            if (id >= words.size() || text.size() >= UINT32_MAX)
                throw std::runtime_error("Invalid corpus index");
            if (id) suffixes.push_back(text.size());
            text.push_back(id && words[id].phones.front() == "-" ? 0 : id);
        }
        if (!tokens.eof()) throw std::runtime_error("Incomplete corpus");
        text.push_back(0);
        std::sort(suffixes.begin(), suffixes.end(), [&](uint32_t a, uint32_t b) {
            while (text[a] && text[a] == text[b]) { ++a; ++b; }
            return text[a] < text[b];
        });
        nodes.push_back({0,0,0,0,uint32_t(suffixes.size()),0,0});
        size_t depth = 0, limit = 1;
        for (size_t parent = 0; parent < nodes.size(); ++parent) {
            if (parent == limit) { ++depth; limit = nodes.size(); }
            const auto current = nodes[parent];
            uint32_t index = current.begin;
            nodes[parent].begin = nodes.size();
            while (index < current.end) {
                auto token = text[suffixes[index] + depth];
                uint32_t start = index++;
                while (index < current.end && text[suffixes[index] + depth] == token) ++index;
                if (!token || index - start < floor) continue;
                if (nodes.size() >= UINT32_MAX) throw std::runtime_error("Span index exhausted");
                auto first = parent ? current.first : words[token].identity;
                auto shape = current.shape | words[token].contraction | (parent ? 2u : 0u);
                nodes.push_back({uint32_t(parent), token, first, start, index, index - start, shape});
            }
            nodes[parent].end = nodes.size();
        }
        std::cerr << nodes.size() - 1 << " repeated spans\n";
    }

    void write(std::ostream& out, uint32_t id) const {
        if (nodes[id].parent) write(out, nodes[id].parent);
        out << ' ' << nodes[id].word;
    }
};
