// Follow pronunciations one phone at a time. Branch at a word boundary,
// then converge at the same span node after any of the word's readings.
#pragma once
#include "SpanTrie.hpp"
#include <unordered_map>

struct Position {
    uint32_t node = 0, branch = 0, offset = 0;
    bool complete() const { return !offset; }
};

struct Edge {
    char phone;
    Position to;
};

class PhonePaths {
    static constexpr uint32_t Fork = UINT32_MAX;
    static constexpr unsigned Wide = 12;
    const SpanTrie& trie;
    std::vector<std::vector<Edge>> forks;
    std::unordered_map<uint32_t, uint32_t> wide;

    void insert(uint32_t root, uint32_t parent, uint32_t child, const std::string& reading) {
        auto branch = root;
        for (size_t i = 0; i + 1 < reading.size(); ++i) {
            auto& edges = forks[branch];
            auto found = std::find_if(edges.begin(), edges.end(), [&](Edge e) {
                return e.phone == reading[i] && e.to.offset == Fork;
            });
            if (found == edges.end()) {
                uint32_t next = forks.size();
                edges.push_back({reading[i], {parent, next, Fork}});
                forks.emplace_back();
                branch = next;
            } else {
                branch = found->to.branch;
            }
        }
        forks[branch].push_back({reading.back(), {child}});
    }

public:
    explicit PhonePaths(const SpanTrie& spans) : trie(spans) {
        for (uint32_t i = 0; i < trie.nodes.size(); ++i) {
            auto& node = trie.nodes[i];
            if (node.end - node.begin <= Wide) continue;
            uint32_t root = forks.size();
            wide.emplace(i, root);
            forks.emplace_back();
            for (auto j = node.begin; j < node.end; ++j)
                for (auto& reading : trie.words[trie.nodes[j].word].phones)
                    insert(root, i, j, reading);
        }
    }

    template<class F>
    void next(Position p, F visit) const {
        auto& node = trie.nodes[p.node];
        if (p.offset == Fork || (!p.offset && node.end - node.begin > Wide)) {
            for (const auto& edge : forks[p.offset ? p.branch : wide.at(p.node)])
                visit(edge.phone, edge.to);
        } else if (p.offset) {
            auto& reading = trie.words[node.word].phones[p.branch];
            visit(reading[p.offset], p.offset + 1 == reading.size()
                  ? Position{p.node} : Position{p.node, p.branch, p.offset + 1});
        } else {
            for (auto j = node.begin; j < node.end; ++j) {
                auto& readings = trie.words[trie.nodes[j].word].phones;
                for (uint32_t k = 0; k < readings.size(); ++k)
                    visit(readings[k][0], readings[k].size() == 1 ? Position{j} : Position{j,k,1});
            }
        }
    }
};
