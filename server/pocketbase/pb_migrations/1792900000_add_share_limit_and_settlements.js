/// <reference path="../pb_data/types.d.ts" />

// Version 3 of the app: a share limit for each group, and the treasurer's
// decision about an overpayment (refund, keep as credit, or move to savings).
//
// PocketBase runs it the next time it starts. Groups made before this have
// no limit set here (their share limit on the phone is 5), so reset the demo
// data if a demo group must keep the limit of 5.

migrate((app) => {
  const groups = app.findCollectionByNameOrId("groups");
  // Most shares one member may buy at one meeting. 0 means no limit.
  groups.fields.add(new NumberField({
    name: "maxSharesPerMeeting", onlyInt: true, min: 0, max: 1000,
  }));
  app.save(groups);

  const entries = app.findCollectionByNameOrId("ledger_entries");
  entries.fields.add(new SelectField({
    name: "outcome",
    maxSelect: 1,
    values: ["refund", "keepAsCredit", "carryToSavings"],
  }));
  entries.fields.getByName("type").values = [
    "contribution", "loan", "repayment", "correction", "socialFund", "fine",
    "overpaymentSettled",
  ];
  // The outcome, like the other money fields, cannot change once saved.
  entries.updateRule = [
    "@request.body.groupId = groupId",
    "@request.body.memberId = memberId",
    "@request.body.type = type",
    "@request.body.amountUgx = amountUgx",
    "@request.body.correctsEntryId = correctsEntryId",
    "@request.body.loanId = loanId",
    "@request.body.shares = shares",
    "@request.body.monthlyChargePercent = monthlyChargePercent",
    "@request.body.outcome = outcome",
  ].join(" && ");
  app.save(entries);
}, (app) => {
  const groups = app.findCollectionByNameOrId("groups");
  groups.fields.removeByName("maxSharesPerMeeting");
  app.save(groups);

  const entries = app.findCollectionByNameOrId("ledger_entries");
  entries.fields.removeByName("outcome");
  entries.fields.getByName("type").values = [
    "contribution", "loan", "repayment", "correction", "socialFund", "fine",
  ];
  app.save(entries);
});
