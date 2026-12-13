// Intersect the two pronunciation paths, allowing the bounded class rewrite
// learned in Python. Emit a superset for the full distance and ranking check.
#include "PhonePaths.hpp"
#include <atomic>
#include <array>
#include <fstream>
#include <mutex>
#include <thread>
#include <unordered_set>

using namespace std;
using Mask = vector<uint64_t>;
struct Rewrite {
    unsigned source, target;
    bool prefix, suffix;
    Mask left, right, tailLeft, tailRight;
    bool split = false;
};

uint64_t bit(char c) { return uint64_t(1) << (c - 'A'); }

void parse(const string& text, Mask& begin, Mask& end, bool& split) {
    if (text == "-") return;
    istringstream input(text);
    auto part = &begin;
    for (string item; getline(input, item, ',');) {
        if (item == "*") {
            part = &end;
            split = true;
        } else {
            uint64_t mask = 0;
            for (char c : item) mask |= bit(c);
            part->push_back(mask);
        }
    }
}

struct Pair {
    Position a, b;
    int rule, phase;
    bool operator==(const Pair& p) const {
        return a.node == p.a.node && a.offset == p.a.offset && a.branch == p.a.branch &&
               b.node == p.b.node && b.offset == p.b.offset && b.branch == p.b.branch &&
               rule == p.rule && phase == p.phase;
    }
};

struct PairHash {
    size_t operator()(const Pair& p) const {
        return (p.a.node * 2654435761u ^ p.b.node * 3713633u) +
               13 * p.a.offset + 43 * p.b.offset + 577 * p.rule + 113 * p.phase;
    }
};

class Join {
    const SpanTrie& trie;
    const PhonePaths& paths;
    const vector<Rewrite>& rules;
    vector<Pair> seen = vector<Pair>(1 << 19);
    unordered_set<uint64_t> output;
    // Nonnegative phases count the required intervening phones before a
    // second change. Negative phases are the unchanged prefix or suffix.
    static constexpr int Prefix = -1, Suffix = -2;

    bool distinct(Position a, Position b) const {
        return !a.node || !b.node || trie.nodes[a.node].first != trie.nodes[b.node].first;
    }

    void emit(Position a, Position b, int rule) {
        if (!a.complete() || !b.complete() || !a.node || !b.node) return;
        auto& x = trie.nodes[a.node];
        auto& y = trie.nodes[b.node];
        if (trie.words[x.word].identity == trie.words[y.word].identity) return;
        if (rule >= 0 && (x.shape != rules[rule].source || y.shape != rules[rule].target)) return;
        output.insert((uint64_t(a.node) << 32) | b.node);
    }

    void replace(Position a, Position b, int id, bool tail, size_t i = 0, size_t j = 0) {
        if (!distinct(a,b)) return;
        auto& rule = rules[id];
        auto& x = tail ? rule.tailLeft : rule.left;
        auto& y = tail ? rule.tailRight : rule.right;
        if (i < x.size() && j < y.size()) {
            paths.next(a, [&](char c, Position p) {
                if (x[i] & bit(c)) paths.next(b, [&](char d, Position q) {
                    if ((y[j] & bit(d)) && (tail || i || c != d))
                        replace(p,q,id,tail,i+1,j+1);
                });
            });
        } else if (i < x.size()) {
            paths.next(a, [&](char c, Position p) {
                if (x[i] & bit(c)) replace(p,b,id,tail,i+1,j);
            });
        } else if (j < y.size()) {
            paths.next(b, [&](char d, Position q) {
                if (y[j] & bit(d)) replace(a,q,id,tail,i,j+1);
            });
        } else if (rule.split && !tail) {
            walk(a,b,id,2);
        } else if (rule.suffix) {
            copyPhone(a,b,id,Suffix);
        } else {
            emit(a,b,id);
        }
    }

    void copyPhone(Position a, Position b, int id, int phase) {
        paths.next(a, [&](char c, Position p) {
            paths.next(b, [&](char d, Position q) {
                if (c == d) walk(p,q,id,phase > 0 ? phase-1 : phase);
            });
        });
    }

    void walk(Position a, Position b, int id, int phase) {
        if (!distinct(a,b)) return;
        if (a.complete() || b.complete()) {
            Pair key{a,b,id,phase};
            auto& entry = seen[PairHash{}(key) % seen.size()];
            if (entry == key) return;
            entry = key;
        }
        if (phase < 0) emit(a,b,id);
        if (phase == Prefix) {
            for (size_t k = 0; k < rules.size(); ++k)
                if (rules[k].prefix) replace(a,b,k,false);
        } else if (phase == 0) {
            replace(a,b,id,true);
        }
        copyPhone(a,b,id,phase);
    }

public:
    Join(const SpanTrie& t, const PhonePaths& paths, const vector<Rewrite>& rules)
        : trie(t), paths(paths), rules(rules) {}

    void run(Position a, Position b, int rule, mutex& writer) {
        if (rule < 0) walk(a,b,-1,Prefix);
        else replace(a,b,rule,false);
        lock_guard<mutex> lock(writer);
        for (auto pair : output) {
            uint32_t x = pair >> 32, y = uint32_t(pair);
            cout << trie.nodes[x].count;
            trie.write(cout, x);
            cout << '\t' << trie.nodes[y].count;
            trie.write(cout, y);
            cout << '\n';
        }
        output.clear();
    }
};

int main(int argc, char** argv) {
    if (argc != 5) return 1;
    ios::sync_with_stdio(false);
    cin.tie(nullptr);
    ifstream input(argv[1]);
    if (!input) return 1;
    vector<Rewrite> rules;
    Rewrite r{};
    string x,y;
    while (input >> r.source >> r.target >> r.prefix >> r.suffix >> x >> y) {
        parse(x,r.left,r.tailLeft,r.split);
        parse(y,r.right,r.tailRight,r.split);
        rules.push_back(std::move(r));
        r = {};
    }
    if (!input.eof()) return 1;
    SpanTrie trie;
    ifstream words(argv[3]), tokens(argv[4]);
    if (!words || !tokens) return 1;
    trie.build(words, tokens, stoul(argv[2]));
    PhonePaths paths(trie);
    vector<Pair> jobs;
    paths.next({}, [&](char c, Position a) {
        paths.next({}, [&](char d, Position b) {
            if (c == d) jobs.push_back({a,b,-1,0});
        });
    });
    for (size_t i = 0; i < rules.size(); ++i)
        if (!rules[i].prefix) jobs.push_back({{},{},int(i),0});
    mutex writer;
    atomic<size_t> next{0};
    array<thread,6> workers;
    for (auto& worker : workers) worker = thread([&] {
        Join join(trie,paths,rules);
        for (size_t i = next++; i < jobs.size(); i = next++) {
            auto& job = jobs[i];
            join.run(job.a,job.b,job.rule,writer);
        }
    });
    for (auto& worker : workers) worker.join();
    return cout.flush() ? 0 : 1;
}
