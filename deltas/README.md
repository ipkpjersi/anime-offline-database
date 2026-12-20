# Delta updates

A delta update replaces the files of the **latest** release between two weekly releases. Each one adds two
logs to this directory:

* `<year>-<week>_<date>_<time>-delta-updates.txt.gz` lists only what has changed: every entry that was merged, split,
  added, removed or changed compared to the previous files of the **latest** release.
* `<year>-<week>_<date>_<time>-delta-full.txt.gz` contains the same list and the complete merge and review logs. These
  also contain the matches which were confirmed, rejected or not decided.

Download a file and read it using `zless`.
