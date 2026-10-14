# Plan check

`validate_bundle.py` checks the consistency of the plan:

- 14 phases `00…13`, each with the mandatory sections and steps `**NN.k**` with consecutive numbers;
- every phase is in the `STATUS.md` and `ROADMAP.md` tables; hard dependencies refer only to earlier phases;
- the phase numbers in `ACCEPTANCE.md` exist, and the `Ann` criteria from the phase files are in `ACCEPTANCE.md`;
- local Markdown links lead to existing files, and their `#anchor` parts to existing headings;
- no old bundle paths are left anywhere except the ADRs;
- the launch assignments refer to `START-HERE.md` and the repository path;
- the main materials exist.

Run from the repository root: `python3 validation/validate_bundle.py`. Run it after any plan edit, including at the end of a phase if documents were changed.

File integrity and history are provided by Git (ADR-007), so a checksum manifest is no longer needed. The document check does not replace the native build / test and does not close app criteria.
