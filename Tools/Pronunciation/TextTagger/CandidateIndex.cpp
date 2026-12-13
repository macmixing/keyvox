// Build-time exact join on complete phone streams. Class masks only retrieve
// possible neighbors. Python owns admissibility, evidence and final ranking.
#include <algorithm>
#include <cstdint>
#include <deque>
#include <array>
#include <thread>
#include <mutex>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <string_view>
#include <unordered_map>
#include <unordered_set>
#include <vector>

using namespace std;

struct Span {
    unsigned shape, first, last;
};

struct Pattern {
    unsigned source, target;
    bool prefix, suffix, reverse;
    vector<string> input, output;
    size_t gap;
};

vector<string> masks(const string &spec) {
    vector<string> result;
    if (spec == "-") return result;
    istringstream parts(spec);
    for (string part; getline(parts, part, ',');) result.push_back(part);
    return result;
}

class Index {
    deque<string> storage;
    unordered_multimap<string_view, uint32_t> streams;
    vector<Span> spans;
    vector<uint32_t> owner;
    // Most rewrites have no observed counterpart. Avoid a large index lookup for
    // definite misses. Positive fingerprints always require full byte equality.
    vector<bool> present;
    size_t fingerprint(string_view s) const { return hash<string_view>{}(s) % present.size(); }
    static thread_local unordered_set<uint64_t> emitted;
    mutex writer;
    vector<vector<Pattern>> rules{4};

    void match(uint32_t id, string_view query, const Pattern *rule) {
        if (!present[fingerprint(query)]) return;
        auto range = streams.equal_range(query);
        for (auto it = range.first; it != range.second; ++it) {
            uint32_t other = it->second;
            if (rule && spans[other].shape != rule->target) continue;
            if (spans[id].first == spans[other].first || spans[id].last == spans[other].last) continue;
            bool reverse = rule && rule->reverse;
            uint32_t left = reverse ? other : id, right = reverse ? id : other;
            emitted.insert((uint64_t(left) << 32) | right);
        }
    }

    void expand(uint32_t id, const Pattern &rule, string &query, size_t offset, size_t n, string_view unchanged) {
        if (n == rule.output.size()) {
            match(id, query, &rule);
            return;
        }
        if (rule.output[n] == "*") {
            query.replace(offset, unchanged.size(), unchanged);
            expand(id, rule, query, offset + unchanged.size(), n + 1, unchanged);
        } else {
            for (char c : rule.output[n]) {
                query[offset] = c;
                expand(id, rule, query, offset + 1, n + 1, unchanged);
            }
        }
    }

    void neighbors(uint32_t id, string_view stream, const Pattern &rule, size_t extra) {
        const size_t length = rule.input.size() + extra;
        if (length + rule.prefix + rule.suffix > stream.size()) return;
        size_t start = rule.suffix ? size_t(rule.prefix) : stream.size() - length;
        for (size_t i = start; i + length <= stream.size(); ++i) {
            if (bool(i) != rule.prefix || (i + length < stream.size()) != rule.suffix) break;
            size_t k = 0;
            for (; k < rule.input.size(); ++k) {
                if (k == rule.gap) continue;
                char phone = stream[i + k + (k > rule.gap ? extra : 0)];
                if (rule.input[k].find(phone) == string::npos) break;
            }
            if (k != rule.input.size()) continue;
            string query(stream);
            query.replace(i, length, rule.output.size() + extra, ' ');
            string_view copy = extra ? stream.substr(i + rule.gap, extra + 1) : string_view();
            expand(id, rule, query, i, 0, copy);
        }
    }

public:
    void load(istream &patterns) {
        Pattern rule{};
        string from, to;
        while (patterns >> rule.source >> rule.target >> rule.prefix >> rule.suffix >> from >> to) {
            rule.input = masks(from);
            rule.output = masks(to);
            // Enumerate the shorter replacement, preserving the learned direction.
            rule.reverse = rule.input.size() < rule.output.size();
            if (rule.reverse) {
                swap(rule.source, rule.target);
                swap(rule.input, rule.output);
            }
            rule.gap = find(rule.input.begin(), rule.input.end(), "*") - rule.input.begin();
            rules.at(rule.source).push_back(rule);
        }
        Span s{};
        string line;
        while (cin >> s.shape >> s.first >> s.last && getline(cin, line)) {
            size_t start = 1;
            while (start < line.size()) {
                size_t end = line.find(' ', start);
                storage.emplace_back(line, start, end - start);
                owner.push_back(spans.size());
                if (end == string::npos) break;
                start = end + 1;
            }
            spans.push_back(s);
        }
        streams.reserve(storage.size());
        present.resize(32 * storage.size() + 1);
        for (size_t i = 0; i < storage.size(); ++i) {
            streams.emplace(storage[i], owner[i]);
            present[fingerprint(storage[i])] = true;
        }
    }

    void join() {
        array<thread, 6> workers;
        for (size_t k = 0; k < workers.size(); ++k) {
            workers[k] = thread([this, k, stride = workers.size()] {
                for (size_t n = k; n < storage.size(); n += stride) {
                    const uint32_t id = owner[n];
                    string_view stream = storage[n];
                    match(id, stream, nullptr);
                    for (const auto &rule : rules.at(spans[id].shape)) {
                        if (rule.gap == rule.input.size()) {
                            neighbors(id, stream, rule, 0);
                        } else {
                            for (size_t extra = 1; extra + rule.input.size() <= stream.size(); ++extra)
                                neighbors(id, stream, rule, extra);
                        }
                    }
                }
                lock_guard<mutex> lock(writer);
                for (uint64_t pair : emitted)
                    cout << (pair >> 32) << ' ' << uint32_t(pair) << '\n';
            });
        }
        for (auto &worker : workers) worker.join();
    }
};

thread_local unordered_set<uint64_t> Index::emitted;

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    ios::sync_with_stdio(false);
    cin.tie(nullptr);
    ifstream rules(argv[1]);
    if (!rules) return 1;
    Index index;
    index.load(rules);
    if (!cin.eof() || !rules.eof()) return 1;
    index.join();
    return cout.flush() ? 0 : 1;
}
