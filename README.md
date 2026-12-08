# Batch Trace Gap

Trace which output lots and dispatch records in a small workshop may depend on one input lot. Useful when a supplier corrects a batch label or a shop discovers a finishing defect. The report includes an evidence chain and checks the whole snapshot for missing or contradictory records.

## Try it

Requires Perl 5.26+ and core modules only. Run from this directory:

```sh
perl audit.pl examples/woodshop.json board-16
prove -v t
```

The synthetic woodshop example traces `board-16` through `saw-14` to panels and through `assembly-9` to crates. It reports `pickup-27` as linked, flags a dispatch with an unknown lot, and finds that `stand-4` lacks production evidence. This demo intentionally exits 1.

## Input and interpretation

Supply a JSON object with three arrays: `lots` records have `id` and `kind` (`source` or `produced`), `transformations` have `id` plus nonempty `inputs` and `outputs` arrays of lot IDs, and `dispatches` have `id` and `lot`. IDs are unique within each record type and use 1–60 ASCII letters, digits, dots, underscores or hyphens, starting with a letter or digit. Use a consistent ID per physical lot throughout the snapshot. Inputs are capped at 1 MB and 100,000 expanded input-to-output pairs.

- Every transformation links all of its recorded inputs to all outputs. Split mixed events into narrower records when their routing is known.
- Each reached lot gets one shortest evidence chain via its `via.from` and `via.event`, with ties broken deterministically by lot/event ordering. An unknown lot can remain on the trace, but is marked as unregistered.
- Findings cover the whole input, including disconnected components. A cycle-edge is a witness, not an enumeration of all walks in a cycle. A source lot should not have a producer, and a produced lot should have exactly one.
- Exit 0 means no findings within the supplied snapshot, 1 means review the JSON findings, and 2 means invalid input or invocation.

This is a read-only local audit for non-safety-critical workshop records. It does not infer dates, quantities, whether an unrecorded dispatch happened, or whether a shipment actually contained a given input. It is not a recall or compliance system.

MIT licensed.
