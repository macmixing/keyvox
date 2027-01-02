# WordNet lexical indexes

This directory contains the four unchanged lexical index files and the irregular
noun and verb forms consumed by the portable KeyVox analyzer from the official
WordNet 3.0 distribution. The irregular forms leave out the 3 entries that match
the typing models' pinned English exclusion list. The data is English-only and supplies lexical
part-of-speech membership and the base forms of words; it does not replace
KeyVox's pronunciation lexicon or user dictionary.

`sources.lock.json` pins the official archive and every distributed file. The
WordNet license permits commercial use, copying, modification, and distribution
without a fee or royalty when its copyright notice and disclaimer are retained
on all copies. Princeton's name may not be used in advertising or publicity.

`write_money_words.py` writes the word list `KeyVoxStyleRewrite` bundles as
`money_words.txt`: words mostly used about money, cost, and worth, chosen by
the noun, verb, and adjective definitions, relations, and use counts of the same
archive.

`write_quantity_words.py` writes the lists `KeyVoxLinguistics` bundles as
`quantity_nouns.txt`, `unit_names.txt`, and `setting_verbs.txt`: nouns for things
with a value, units, and verbs that set or keep a value. They are chosen by the
categories, definitions, relations, and use counts of the same archive, without
the words on the typing models' pinned English exclusion list.

`write_name_titles.py` writes the list `KeyVoxLinguistics` bundles as
`name_titles.txt`: titles, relatives, and days of the week, which stand before a
person's name without being a part of it. They are chosen by the relations and
use counts of the same archive, without common first names and the words that
hold a term of the same exclusion list. The titles of aristocrats, which are
mostly first names today, go to `aristocrat_titles.txt`.

`write_region_names.py` writes the list `KeyVoxLinguistics` bundles as
`region_names.txt`: countries, states, provinces, counties, and islands, chosen
by the relations of the same archive, without the words that hold a term of the
same exclusion list.

The full WordNet data files, examples, glosses, and binaries are not distributed.
Only `index.noun`, `index.verb`, `index.adj`, `index.adv`, `noun.exc`, and `verb.exc`
are included because those are the only assets read by KeyVox.
