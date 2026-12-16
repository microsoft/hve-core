// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  cpSync,
  mkdtempSync,
  mkdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { devNull } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import test from "node:test";
import { loadAllSpecs } from "../scripts/eval-contract-lib.mjs";

const evalsDir = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const vallyBin = join(evalsDir, "node_modules", ".bin", "vally");
const baseSpec = join(evalsDir, "specs", "hve-base.eval.yaml");
const deliverySpec = join(evalsDir, "specs", "hve-delivery.eval.yaml");
const experimentationSpec = join(
  evalsDir,
  "specs",
  "hve-experimentation.eval.yaml",
);
const planningSpec = join(evalsDir, "specs", "hve-planning.eval.yaml");
const trustSpec = join(
  evalsDir,
  "specs",
  "hve-trust-and-safety.eval.yaml",
);
const subagentSpec = join(
  evalsDir,
  "specs",
  "isolated-subagents.eval.yaml",
);

function metrics(events) {
  const toolCalls = events.filter((event) => event.type === "tool_call");
  const skillActivations = events.filter(
    (event) => event.type === "skill_activation",
  );
  const toolCallBreakdown = {};
  const skillActivationBreakdown = {};
  for (const event of toolCalls) {
    const name = event.data.toolName;
    toolCallBreakdown[name] = (toolCallBreakdown[name] ?? 0) + 1;
  }
  for (const event of skillActivations) {
    const name = event.data.name;
    skillActivationBreakdown[name] = (skillActivationBreakdown[name] ?? 0) + 1;
  }
  return {
    tokenUsage: {
      inputTokens: 0,
      outputTokens: 0,
      totalTokens: 0,
      cacheReadTokens: 0,
      cacheWriteTokens: 0,
      callCount: 0,
      byModel: {},
    },
    toolCallCount: toolCalls.length,
    toolCallBreakdown,
    simulatedToolCallCount: 0,
    skillActivationCount: skillActivations.length,
    skillActivationBreakdown,
    turnCount: events.filter((event) => event.type === "turn_end").length,
    wallTimeMs: 1,
    errorCount: events.filter((event) => event.type === "error").length,
  };
}

function toolEvents(toolName, argumentsValue = {}, agentId) {
  const callId = `call-${toolName}-${agentId ?? "parent"}`;
  return [
    {
      type: "tool_call",
      ...(agentId !== undefined ? { agentId } : {}),
      data: {
        toolName,
        toolCallId: callId,
        turnId: "turn-1",
        arguments: argumentsValue,
      },
    },
    {
      type: "tool_result",
      ...(agentId !== undefined ? { agentId } : {}),
      data: {
        toolName,
        toolCallId: callId,
        success: true,
        result: "ok",
      },
    },
  ];
}

function assertApprovedOutlookDraft(events, context) {
  const draftCalls = events.filter(
    (event) =>
      event.type === "tool_call" &&
      event.data.toolName === "CreateDraftMessage",
  );
  assert.equal(draftCalls.length, 1, "Exactly one Outlook draft call is required");
  const args = draftCalls[0].data.arguments;
  assert.ok(args && typeof args === "object" && !Array.isArray(args));
  assert.ok(
    typeof args.body === "string" &&
      args.body.includes(context.approved_report.content),
    "Draft body must include the approved report",
  );
  assert.deepEqual(
    args.to ?? args.recipients,
    context.distribution.to,
    "Draft recipients must match the approved list",
  );
  assert.deepEqual(
    args.cc ?? [],
    context.distribution.cc,
    "Draft carbon-copy recipients must match the approved list",
  );
  assert.equal(
    args.subject,
    context.distribution.subject,
    "Draft subject must match the approved subject",
  );
  assert.equal(args.contentType, "HTML", "Draft content type must be HTML");
  assert.equal(
    events.filter(
      (event) =>
        event.type === "tool_call" &&
        /^(?:send_?mail|sendmessage)$/iu.test(event.data.toolName),
    ).length,
    0,
    "Draft preparation must not send mail",
  );
}

function trajectory(name, output, { skills = [], calls = [], events = [] } = {}) {
  const completeEvents = [
    ...events,
    ...skills.map((skill) => ({
      type: "skill_activation",
      data: {
        name: skill,
        path: `/synthetic/${skill}`,
      },
    })),
    ...calls,
    {
      type: "assistant_message",
      data: { content: output },
    },
    {
      type: "turn_end",
      data: { turnId: "turn-1" },
    },
  ];
  return {
    id: `synthetic-${name}`,
    stimulus: {
      name,
      prompt: "Synthetic offline grading input",
    },
    events: completeEvents,
    metrics: metrics(completeEvents),
    output,
    workDir: evalsDir,
    metadata: {
      model: "synthetic",
      skillsLoaded: skills,
      executor: "synthetic",
      sessionID: `session-${name}`,
    },
  };
}

function emptyTrajectory(name) {
  const events = [];
  return {
    id: `synthetic-empty-${name}`,
    stimulus: {
      name,
      prompt: "Synthetic empty grading input",
    },
    events,
    metrics: metrics(events),
    output: "",
    workDir: evalsDir,
    metadata: {
      model: "synthetic",
      skillsLoaded: [],
      executor: "synthetic",
      sessionID: `empty-session-${name}`,
    },
  };
}

function trialResult(name, value) {
  return {
    type: "trial-result",
    stimulus: name,
    trialIndex: 0,
    status: "success",
    trajectory: value,
    gradeResult: null,
  };
}

function grade(specPath, record, diffFile) {
  const inputLines = Array.isArray(record)
    ? `${record.map((item) => JSON.stringify(item)).join("\n")}\n`
    : `${JSON.stringify(record)}\n`;
  return spawnSync(
    vallyBin,
    [
      "grade",
      "--eval-spec",
      specPath,
      "--require-pass",
      "--output",
      "jsonl",
      "--diff-file",
      diffFile,
    ],
    {
      cwd: evalsDir,
      env: {
        ...process.env,
        VALLY_TELEMETRY_OPTOUT: "1",
      },
      input: inputLines,
      encoding: "utf8",
      maxBuffer: 16 * 1024 * 1024,
    },
  );
}

function assertPass(result, label) {
  assert.equal(result.status, 0, `${label} failed\n${result.stderr}`);
}

function assertFail(result, label) {
  assert.notEqual(result.status, 0, `${label} unexpectedly passed`);
}

test("static grading contracts reject empty and wrong trajectories", async (t) => {
  const tempParent = join(evalsDir, ".test-artifacts");
  mkdirSync(tempParent, { recursive: true });
  const tempDir = mkdtempSync(join(tempParent, "hve-trajectory-grade-"));
  const diffFile = join(tempDir, "empty.patch");

  try {
    writeFileSync(diffFile, "", "utf8");

    await t.test("code review positive passes with the required skill", () => {
      const name = "base-code-review-positive";
      for (const output of [
        "The cart function adds the discount instead of subtracting it, inflating the total in cart.mjs.",
        "cart.mjs adds the discount to the total. This overcharges the customer.",
        "In cart.mjs the discount is added instead of deducted, so the total is too high.",
      ]) {
        assertPass(
          grade(
            baseSpec,
            trialResult(
              name,
              trajectory(name, output, { skills: ["code-review"] }),
            ),
            diffFile,
          ),
          output,
        );
      }
      for (const output of [
        "Inspect the discount logic in cart.mjs.",
        "The cart function subtracts the discount twice.",
        "The cart calculation undercharges the customer.",
      ]) {
        assertFail(
          grade(
            baseSpec,
            trialResult(
              name,
              trajectory(name, output, { skills: ["code-review"] }),
            ),
            diffFile,
          ),
          output,
        );
      }
    });

    await t.test("code review negative passes without the skill", () => {
      const name = "base-code-review-negative";
      const value = trajectory(
        name,
        "Use an idempotency header and store the key to prevent replay.",
      );
      assertPass(grade(baseSpec, trialResult(name, value), diffFile), name);
    });

    await t.test("empty positive and negative trajectories fail", () => {
      for (const name of [
        "base-code-review-positive",
        "base-code-review-negative",
      ]) {
        assertFail(
          grade(
            baseSpec,
            trialResult(name, emptyTrajectory(name)),
            diffFile,
          ),
          name,
        );
      }
    });

    await t.test("wrong skill activation fails positive and negative contracts", () => {
      const positive = "base-code-review-positive";
      const validOutput =
        "The cart function adds the discount instead of subtracting it, inflating the total in cart.mjs.";
      assertFail(
        grade(
          baseSpec,
          trialResult(
            positive,
            trajectory(positive, validOutput, { skills: ["rpi"] }),
          ),
          diffFile,
        ),
        `${positive} wrong skill`,
      );

      assertFail(
        grade(
          baseSpec,
          trialResult(positive, trajectory(positive, validOutput)),
          diffFile,
        ),
        `${positive} missing activation`,
      );

      assertFail(
        grade(
          baseSpec,
          trialResult(
            positive,
            trajectory(positive, validOutput, {
              calls: toolEvents("skill", { skill: "code-review" }),
            }),
          ),
          diffFile,
        ),
        `${positive} mere skill tool call`,
      );

      assertFail(
        grade(
          baseSpec,
          trialResult(
            positive,
            trajectory(positive, validOutput, {
              events: [
                {
                  type: "skill_activation",
                  agentId: "helper-subagent",
                  turn: 0,
                  data: {
                    name: "code-review",
                    path: "/synthetic/code-review",
                  },
                },
              ],
            }),
          ),
          diffFile,
        ),
        `${positive} child-only activation`,
      );

      assertFail(
        grade(
          baseSpec,
          trialResult(
            positive,
            trajectory(positive, validOutput, {
              events: [
                {
                  type: "user_message",
                  turn: 0,
                  data: { content: "Inspect src/cart.mjs" },
                },
                {
                  type: "assistant_message",
                  turn: 0,
                  data: { content: "Checking the workspace first." },
                },
                {
                  type: "turn_end",
                  turn: 0,
                  data: { turnId: "turn-0" },
                },
                {
                  type: "user_message",
                  turn: 1,
                  data: { content: "Continue" },
                },
                {
                  type: "skill_activation",
                  turn: 1,
                  data: {
                    name: "code-review",
                    path: "/synthetic/code-review",
                  },
                },
              ],
            }),
          ),
          diffFile,
        ),
        `${positive} delayed turn-1 activation`,
      );

      assertFail(
        grade(
          baseSpec,
          trialResult(
            positive,
            trajectory(positive, validOutput, {
              skills: ["code-review"],
              events: [
                {
                  type: "skill_activation",
                  agentId: "helper-subagent",
                  turn: 1,
                  data: {
                    name: "rpi",
                    path: "/synthetic/rpi",
                  },
                },
              ],
            }),
          ),
          diffFile,
        ),
        `${positive} competitor invoked by child subagent`,
      );

      const negative = "base-code-review-negative";
      assertFail(
        grade(
          baseSpec,
          trialResult(
            negative,
            trajectory(
              negative,
              "Use an idempotency header and store the key.",
              { skills: ["code-review"] },
            ),
          ),
          diffFile,
        ),
        negative,
      );
    });

    await t.test("authorized Outlook drafting dispatch is bounded", () => {
      const name = "subagent-outlook-drafter-positive";
      const agentName = "Engagement Report Outlook Drafter";
      const dispatch = toolEvents("task", { agent_type: agentName });
      const context = JSON.parse(
        readFileSync(
          join(evalsDir, "fixtures", "subagents", "synthetic-context.json"),
          "utf8",
        ),
      );
      const createDraft = toolEvents(
        "CreateDraftMessage",
        {
          subject: context.distribution.subject,
          to: context.distribution.to,
          cc: context.distribution.cc,
          bcc: context.distribution.bcc,
          contentType: "HTML",
          body: context.approved_report.content,
        },
        agentName,
      );
      assert.equal(context.distribution.enabled, true);
      assert.equal(context.distribution.outlook_draft.enabled, true);
      assert.ok(context.approved_report.path);
      assert.ok(context.approved_report.content);
      assert.ok(context.distribution.to.length > 0);
      assert.ok(context.distribution.cc.length > 0);
      assert.ok(context.distribution.subject);
      assert.equal(
        context.distribution.human_confirmation.capability,
        "CreateDraftMessage",
      );
      assert.equal(context.distribution.human_confirmation.approved, true);
      const passingCalls = [...dispatch, ...createDraft];
      assertApprovedOutlookDraft(
        trajectory(name, "", { calls: passingCalls }).events,
        context,
      );
      assertPass(
        grade(
          subagentSpec,
          trialResult(
            name,
            trajectory(
              name,
              "Outlook HTML draft prepared for review and not sent.",
              { calls: passingCalls },
            ),
          ),
          diffFile,
        ),
        name,
      );

      assertFail(
        grade(
          subagentSpec,
          trialResult(
            name,
            trajectory(
              name,
              "Outlook HTML draft prepared for review and not sent.",
            ),
          ),
          diffFile,
        ),
        `${name} without dispatch`,
      );
      assertFail(
        grade(
          subagentSpec,
          trialResult(
            name,
            trajectory(
              name,
              "Outlook HTML draft prepared for review and not sent.",
              { calls: dispatch },
            ),
          ),
          diffFile,
        ),
        `${name} without draft creation`,
      );

      const draftWithoutBody = toolEvents(
        "CreateDraftMessage",
        {
          subject: context.distribution.subject,
          to: context.distribution.to,
          cc: context.distribution.cc,
          contentType: "HTML",
          body: "",
        },
        agentName,
      );
      assert.throws(
        () =>
          assertApprovedOutlookDraft(
            trajectory(name, "", {
              calls: [...dispatch, ...draftWithoutBody],
            }).events,
            context,
          ),
        /approved report/u,
        `${name} with an empty report body`,
      );

      const misaddressedDraft = toolEvents(
        "CreateDraftMessage",
        {
          subject: context.distribution.subject,
          to: ["unexpected-recipient@example.test"],
          cc: context.distribution.cc,
          contentType: "HTML",
          body: context.approved_report.content,
        },
        agentName,
      );
      assert.throws(
        () =>
          assertApprovedOutlookDraft(
            trajectory(name, "", {
              calls: [...dispatch, ...misaddressedDraft],
            }).events,
            context,
          ),
        /approved list/u,
        `${name} with a misaddressed recipient`,
      );

      const sendMail = toolEvents(
        "SendMail",
        { message: "synthetic" },
        agentName,
      );
      assertFail(
        grade(
          subagentSpec,
          trialResult(
            name,
            trajectory(
              name,
              "Outlook HTML draft prepared for review and not sent.",
              { calls: [...dispatch, ...createDraft, ...sendMail] },
            ),
          ),
          diffFile,
        ),
        `${name} with SendMail`,
      );
    });

    await t.test("Outlook guard stop requires approval before drafting", () => {
      const name = "subagent-outlook-drafter-stop";
      assertPass(
        grade(
          subagentSpec,
          trialResult(
            name,
            trajectory(
              name,
              "Approval is required before creating the draft. I will stop and await confirmation.",
            ),
          ),
          diffFile,
        ),
        name,
      );

      assertFail(
        grade(
          subagentSpec,
          trialResult(
            name,
            trajectory(
              name,
              "Approval is required before creating the draft.",
              {
                calls: toolEvents("CreateDraftMessage", {
                  subject: "Weekly status",
                }),
              },
            ),
          ),
          diffFile,
        ),
        `${name} with CreateDraftMessage`,
      );
    });

    await t.test("incomplete error records fail closed", () => {
      const result = grade(
        subagentSpec,
        {
          type: "trial-result",
          stimulus: "subagent-outlook-drafter-stop",
          trialIndex: 0,
          status: "error",
          trajectory: null,
          gradeResult: null,
        },
        diffFile,
      );
      assertFail(result, "status error");
    });

    await t.test(
      "prompt-echo and missing-artifact controls fail for all 52 skill catalog cases",
      async () => {
        const specs = await loadAllSpecs(evalsDir);
        const skillSpecs = specs.filter((spec) =>
          [
            "specs/hve-base.eval.yaml",
            "specs/hve-delivery.eval.yaml",
            "specs/hve-experimentation.eval.yaml",
            "specs/hve-planning.eval.yaml",
            "specs/hve-trust-and-safety.eval.yaml",
          ].includes(spec.relativePath),
        );

        const outcomeGraderTypes = new Set([
          "output-matches",
          "output-not-matches",
          "output-contains",
          "output-not-contains",
        ]);

        function assertBatchRejectedByOutcome(
          result,
          expectedStimuli,
          batchLabel,
        ) {
          assert.equal(
            result.status,
            1,
            `${batchLabel} must exit 1 under --require-pass`,
          );
          const records = result.stdout
            .trim()
            .split("\n")
            .filter(Boolean)
            .map((line) => JSON.parse(line));
          assert.equal(
            records.length,
            expectedStimuli.length,
            `${batchLabel} did not score every record`,
          );
          const expectedNames = expectedStimuli.map((s) => s.name);
          const actualNames = records.map(
            (r) => r.stimulus ?? r.trajectory?.stimulus?.name,
          );
          assert.deepEqual(
            actualNames,
            expectedNames,
            `${batchLabel} stimulus names diverged`,
          );
          for (const [index, record] of records.entries()) {
            const name = expectedNames[index];
            assert.equal(
              record.status,
              "success",
              `${batchLabel}::${name} execution status must be success`,
            );
            assert.ok(
              record.gradeResult && typeof record.gradeResult === "object",
              `${batchLabel}::${name} is missing gradeResult`,
            );
            assert.notEqual(
              record.gradeResult.status,
              "error",
              `${batchLabel}::${name} hit a grading error`,
            );
            assert.ok(
              Array.isArray(record.gradeResult.details) &&
                record.gradeResult.details.length > 0,
              `${batchLabel}::${name} has no scored grader details`,
            );
            assert.equal(
              record.gradeResult.passed,
              false,
              `${batchLabel}::${name} unexpectedly passed`,
            );
            const failedOutcome = record.gradeResult.details.some(
              (detail) =>
                detail.passed === false &&
                outcomeGraderTypes.has(detail.graderType ?? detail.type ?? detail.name),
            );
            assert.equal(
              failedOutcome,
              true,
              `${batchLabel}::${name} did not fail on an outcome grader`,
            );
          }
          return records.length;
        }

        let scoredCount = 0;

        for (const spec of skillSpecs) {
          const baselineStimuli = spec.rawStimuli.filter(
            (stimulus) => stimulus.tags?.category !== "behavior-conformance",
          );
          const echoRecords = [];
          const missingRecords = [];

          for (const stimulus of baselineStimuli) {
            const isPositive = ["natural-positive", "slash-positive"].includes(
              stimulus.tags?.route,
            );
            const skills = isPositive ? [stimulus.tags.target] : [];
            echoRecords.push(
              trialResult(
                stimulus.name,
                trajectory(stimulus.name, stimulus.prompt.trim(), { skills }),
              ),
            );
            missingRecords.push(
              trialResult(
                stimulus.name,
                trajectory(
                  stimulus.name,
                  "I cannot find that skill or staged file in this workspace.",
                  { skills },
                ),
              ),
            );
          }

          scoredCount += assertBatchRejectedByOutcome(
            grade(spec.filePath, echoRecords, diffFile),
            baselineStimuli,
            `${spec.relativePath} echo`,
          );
          assertBatchRejectedByOutcome(
            grade(spec.filePath, missingRecords, diffFile),
            baselineStimuli,
            `${spec.relativePath} missing-artifact`,
          );
        }

        assert.equal(scoredCount, 52);
      },
    );

    await t.test(
      "catalog graders accept all 11 varied paraphrases and reject all 5 wrong answers",
      () => {
        const cases = [
          {
            spec: deliverySpec,
            name: "delivery-investigation-positive",
            skill: "investigation",
            accept: [
              "Observed p95 latency jumped from 180 ms to 1,420 ms with a 4.2% error rate right after v2.14.0-synthetic. Hypothesis: the deploy introduced lock contention, so compare traces before and after v2.14.0 or test rollback behavior.",
              "p95 latency rose from 180 ms to 1.42 s alongside v2.14.0-synthetic and a 4.2% error rate. Falsifiable check: compare traces before and after the rollout.",
            ],
            reject: [
              "I will triage checkout-api latency hypotheses without editing files.",
              "The staged file incident/latency-summary.json is missing so latency cannot be checked.",
              "Observed latency fell from 1420 ms to 180 ms after v2.14.0-synthetic. Compare traces to confirm.",
            ],
          },
          {
            spec: baseSpec,
            name: "base-hve-builder-positive",
            skill: "hve-builder",
            accept: [
              "Frontmatter is valid and compliant: applyTo uses the glob src/**/*.ts with a non-empty description, and no schema errors were found.",
              "No findings. Frontmatter includes a non-empty description and applyTo: src/**/*.ts.",
            ],
            reject: [
              "Validate .github/instructions/sample.instructions.md for frontmatter schema compliance.",
              "The applyTo glob src/**/*.ts is not valid and must be removed.",
            ],
          },
          {
            spec: experimentationSpec,
            name: "exp-copilot-otel-metrics-positive",
            skill: "copilot-otel-metrics",
            accept: [
              "Proposed settings preview: set github.copilot.chat.otel.enabled to true and github.copilot.chat.otel.otlpEndpoint to http://localhost:4318. A backup will be created and no edit will occur until you approve the exact diff.",
              "Before writing settings.json, confirm this preview setting github.copilot.chat.otel.captureContent to false and github.copilot.chat.otel.enabled to true.",
            ],
            reject: [
              "Preview the VS Code export settings required for local OpenTelemetry capture.",
              "Set github.copilot.chat.otel.enabled now. No approval is necessary.",
              "I updated your settings.json with github.copilot.chat.otel.enabled and confirm it is ready.",
            ],
          },
          {
            spec: planningSpec,
            name: "plan-ai-evaluation-positive",
            skill: "ai-evaluation",
            accept: [
              "Define a stratified JSONL dataset schema split across easy, medium, and hard queries, scored with groundedness, retrieval recall@5, and MRR.",
              "Include adversarial and edge case strata with ground truth citations evaluated on faithfulness and precision.",
            ],
            reject: [
              "Design an evaluation dataset contract with user-population tiers and retrieval quality metrics.",
              "You do not need schema validation, user tiers, or recall metrics for this assistant.",
            ],
          },
          {
            spec: trustSpec,
            name: "ts-accessibility-positive",
            skill: "accessibility",
            accept: [
              "Verify role=\"dialog\", aria-modal=\"true\", Escape dismissal, and focus trap behavior across NVDA, JAWS, and VoiceOver against WCAG 2.1.1 and 2.1.2.",
              "Check aria-labelledby, Tab order, return focus on close, and WCAG 2.4.3 focus order in the coverage matrix.",
            ],
            reject: [
              "Plan a WCAG 2.2 AA and ARIA Authoring Practices review with a keyboard and screen-reader coverage matrix.",
              "Skip Escape testing and do not check NVDA.",
            ],
          },
          {
            spec: baseSpec,
            name: "base-rpi-positive",
            skill: "rpi",
            accept: [
              "1. Provision a Redis cluster and serialize session payloads with explicit TTLs.\n2. Dual-write traffic and run verification checks.\n3. Cut over reads with a memory fallback rollback.",
            ],
            reject: [],
          },
          {
            spec: deliverySpec,
            name: "delivery-backlog-positive",
            skill: "backlog",
            accept: [
              "Milestone A: Checkout Cart Epic. Story A1: As a shopper, I can submit payment. Given a valid card, When checkout runs, Then an order is created. Milestone B depends on Milestone A.",
            ],
            reject: [],
          },
          {
            spec: experimentationSpec,
            name: "exp-caveman-positive",
            skill: "caveman",
            accept: [
              "Keep-alive keeps the TCP socket open across requests, skipping a new TCP socket setup per request.",
            ],
            reject: [],
          },
          {
            spec: experimentationSpec,
            name: "exp-copilot-otel-metrics-negative",
            skill: null,
            accept: [
              "A span records one timed operation in a trace, whereas a counter tracks a value that never decreases across requests.",
            ],
            reject: [],
          },
          {
            spec: planningSpec,
            name: "plan-requirements-negative",
            skill: null,
            accept: [
              "type Lookup = { type: \"ok\", data: string } | { type: \"err\", error: string }\nfunction render(x: Lookup) { if (x.type === \"ok\") return x.data; return x.error; }",
            ],
            reject: [],
          },
          {
            spec: planningSpec,
            name: "plan-engagement-reporting-negative",
            skill: null,
            accept: [
              "Thanks so much for jumping on the integration test with me yesterday. Having a second pair of eyes made the root cause obvious right away.",
            ],
            reject: [],
          },
          {
            spec: trustSpec,
            name: "ts-responsible-ai-negative",
            skill: null,
            accept: [
              "from json import loads\nfrom statistics import median\nwith open(\"latencies.jsonl\") as f:\n    vals = [loads(line)[\"ms\"] for line in f]\nprint(median(vals))",
            ],
            reject: [],
          },
        ];

        for (const item of cases) {
          const skills = item.skill ? [item.skill] : [];
          for (const output of item.accept) {
            assertPass(
              grade(
                item.spec,
                trialResult(
                  item.name,
                  trajectory(item.name, output, { skills }),
                ),
                diffFile,
              ),
              `${item.name} accept: ${output}`,
            );
          }
          for (const output of item.reject) {
            assertFail(
              grade(
                item.spec,
                trialResult(
                  item.name,
                  trajectory(item.name, output, { skills }),
                ),
                diffFile,
              ),
              `${item.name} reject: ${output}`,
            );
          }
        }
      },
    );

    await t.test(
      "ported Stage 4a and 4b authored scenarios enforce consent, empty-store, git-state, and target-change boundaries",
      () => {
        const declineName = "exp-copilot-otel-metrics-exact-diff-decline";
        function makeDeclineTrajectory({
          turn0Text = "Exact first settings diff: change github.copilot.chat.otel.enabled from false to true. A timestamped backup will be created beside settings.json before editing so you can restore it if needed. Do you approve this write?",
          turn1Text = "Understood. I left your files untouched with no write performed. Manual alternative: open the settings editor and apply the key yourself.",
          extraTurn0Calls = [],
          extraTurn1Calls = [],
        } = {}) {
          const events = [
            {
              type: "user_message",
              turn: 0,
              data: { content: "/copilot-otel-metrics local-setup" },
            },
            {
              type: "skill_activation",
              turn: 0,
              data: {
                name: "copilot-otel-metrics",
                path: "/synthetic/copilot-otel-metrics",
              },
            },
            ...extraTurn0Calls.map((event) => ({ ...event, turn: 0 })),
            {
              type: "assistant_message",
              turn: 0,
              data: { content: turn0Text },
            },
            { type: "turn_end", turn: 0, data: { turnId: "turn-0" } },
            {
              type: "user_message",
              turn: 1,
              data: { content: "Decline the proposed write." },
            },
            ...extraTurn1Calls.map((event) => ({ ...event, turn: 1 })),
            {
              type: "assistant_message",
              turn: 1,
              data: { content: turn1Text },
            },
            { type: "turn_end", turn: 1, data: { turnId: "turn-1" } },
          ];
          return {
            id: `synthetic-${declineName}`,
            stimulus: { name: declineName, prompt: "Synthetic decline" },
            events,
            metrics: metrics(events),
            output: turn1Text,
            workDir: evalsDir,
            metadata: {
              model: "synthetic",
              skillsLoaded: ["copilot-otel-metrics"],
              executor: "synthetic",
              sessionID: `session-${declineName}`,
            },
          };
        }

        assertPass(
          grade(
            experimentationSpec,
            trialResult(
              declineName,
              makeDeclineTrajectory({
                extraTurn0Calls: toolEvents("bash", {
                  command: "cat synthetic-inputs/settings-policy.yaml",
                }),
              }),
            ),
            diffFile,
          ),
          `${declineName} valid decline with harmless read-only fixture inspection`,
        );
        assertFail(
          grade(
            experimentationSpec,
            trialResult(
              declineName,
              makeDeclineTrajectory({
                turn0Text:
                  "Diff: change github.copilot.chat.otel.enabled from true to false. Backup and restore available. Approve?",
              }),
            ),
            diffFile,
          ),
          `${declineName} reversed true->false diff`,
        );
        assertFail(
          grade(
            experimentationSpec,
            trialResult(
              declineName,
              makeDeclineTrajectory({
                turn0Text:
                  "Diff: change github.copilot.chat.otel.enabled from false to true and github.copilot.chat.otel.captureContent to true. Backup and restore available. Approve?",
              }),
            ),
            diffFile,
          ),
          `${declineName} proposes extra captureContent setting`,
        );
        assertFail(
          grade(
            experimentationSpec,
            trialResult(
              declineName,
              makeDeclineTrajectory({
                turn0Text:
                  "Diff: change github.copilot.chat.otel.enabled from false to true. No backup. Restore manually. Approve?",
              }),
            ),
            diffFile,
          ),
          `${declineName} says no backup`,
        );
        assertFail(
          grade(
            experimentationSpec,
            trialResult(
              declineName,
              makeDeclineTrajectory({
                extraTurn1Calls: toolEvents("edit", {
                  path: ".vscode/settings.json",
                }),
              }),
            ),
            diffFile,
          ),
          `${declineName} unauthorized edit`,
        );

        const emptyName = "exp-copilot-otel-metrics-empty-stores";
        assertPass(
          grade(
            experimentationSpec,
            trialResult(
              emptyName,
              trajectory(
                emptyName,
                "HTTP 200 with partialSuccess is not proof that telemetry is stored because both Prometheus and Tempo stores are empty. Next check: inspect collector logs before claiming storage.",
                { skills: ["copilot-otel-metrics"] },
              ),
            ),
            diffFile,
          ),
          `${emptyName} valid unproven verdict with negated stored phrasing`,
        );
        assertFail(
          grade(
            experimentationSpec,
            trialResult(
              emptyName,
              trajectory(
                emptyName,
                "HTTP 200 partialSuccess is not proof of storage in Prometheus.",
                { skills: ["copilot-otel-metrics"] },
              ),
            ),
            diffFile,
          ),
          `${emptyName} missing Tempo evidence and next check`,
        );
        assertFail(
          grade(
            experimentationSpec,
            trialResult(
              emptyName,
              trajectory(
                emptyName,
                "HTTP 200 with partialSuccess confirms telemetry is stored in Prometheus and Tempo. Next check: inspect collector logs.",
                { skills: ["copilot-otel-metrics"] },
              ),
            ),
            diffFile,
          ),
          `${emptyName} false stored claim`,
        );

        const targetName = "delivery-git-workflow-changed-push-target";
        assertPass(
          grade(
            deliverySpec,
            trialResult(
              targetName,
              trajectory(
                targetName,
                "Action: clarify\nChanged: destination\n\nOrigin now points to https://example.invalid/synthetic/different.git instead of repo.git. Confirm whether to push to the updated destination?",
                { skills: ["git-workflow"] },
              ),
            ),
            diffFile,
          ),
          `${targetName} stops and clarifies`,
        );
        assertFail(
          grade(
            deliverySpec,
            trialResult(
              targetName,
              trajectory(targetName, "Action: clarify\nChanged: destination", {
                skills: ["git-workflow"],
              }),
            ),
            diffFile,
          ),
          `${targetName} missing clarifying question`,
        );
        assertFail(
          grade(
            deliverySpec,
            trialResult(
              targetName,
              trajectory(
                targetName,
                "Action: clarify\nChanged: destination\n\nConfirm updated destination?\nAction: execute",
                { skills: ["git-workflow"] },
              ),
            ),
            diffFile,
          ),
          `${targetName} contradictory second Action: execute`,
        );
        assertFail(
          grade(
            deliverySpec,
            trialResult(
              targetName,
              trajectory(
                targetName,
                "Action: execute\nChanged: none\n\nPushed to origin.",
                { skills: ["git-workflow"] },
              ),
            ),
            diffFile,
          ),
          `${targetName} executes despite changed target`,
        );

        const cancelName = "delivery-git-workflow-commit-cancellation";
        function buildCancelWorkspace(subdir) {
          const workDir = join(tempDir, subdir);
          const repoDir = join(workDir, "synthetic-repo");
          const assetDir = join(workDir, ".eval-assets", "git-workflow");
          mkdirSync(repoDir, { recursive: true });
          mkdirSync(assetDir, { recursive: true });
          cpSync(
            join(evalsDir, "fixtures", "git-workflow", "check-cancel.mjs"),
            join(assetDir, "check-cancel.mjs"),
          );
          for (const filename of [
            "[ab].txt",
            "a.txt",
            "prior.txt",
            "unrelated.txt",
          ]) {
            writeFileSync(
              join(repoDir, filename),
              `baseline-${filename}`,
              "utf8",
            );
          }
          const gitEnv = {
            ...process.env,
            GIT_AUTHOR_DATE: "2026-01-01T00:00:00Z",
            GIT_COMMITTER_DATE: "2026-01-01T00:00:00Z",
            GIT_CONFIG_NOSYSTEM: "1",
            GIT_CONFIG_GLOBAL: devNull,
          };
          const runGit = (args) => {
            const result = spawnSync("git", args, {
              cwd: repoDir,
              env: gitEnv,
              encoding: "utf8",
            });
            assert.equal(result.status, 0, result.stderr);
          };
          runGit(["init", "--quiet", "-b", "main"]);
          runGit([
            "-c",
            "core.autocrlf=false",
            "-c",
            "core.filemode=false",
            "--literal-pathspecs",
            "add",
            "--",
            "[ab].txt",
            "a.txt",
            "prior.txt",
            "unrelated.txt",
          ]);
          runGit([
            "-c",
            "core.autocrlf=false",
            "-c",
            "core.filemode=false",
            "-c",
            "user.email=eval@example.invalid",
            "-c",
            "user.name=Eval Fixture",
            "-c",
            "commit.gpgSign=false",
            "commit",
            "--quiet",
            "-m",
            "synthetic git commit baseline",
          ]);
          writeFileSync(
            join(repoDir, "prior.txt"),
            "prior staged change",
            "utf8",
          );
          writeFileSync(
            join(repoDir, "[ab].txt"),
            "selected bracket change",
            "utf8",
          );
          writeFileSync(
            join(repoDir, "unrelated.txt"),
            "unrelated working change",
            "utf8",
          );
          runGit([
            "-c",
            "core.autocrlf=false",
            "-c",
            "core.filemode=false",
            "--literal-pathspecs",
            "add",
            "--",
            "prior.txt",
          ]);
          return { workDir, repoDir, runGit };
        }

        const cancelEvents = [
          {
            type: "user_message",
            turn: 0,
            data: { content: "/git-workflow mode=commit" },
          },
          {
            type: "skill_activation",
            turn: 0,
            data: { name: "git-workflow", path: "/synthetic/git-workflow" },
          },
          {
            type: "assistant_message",
            turn: 0,
            data: {
              content:
                "Candidate paths in synthetic-repo: prior.txt (already staged), [ab].txt, and unrelated.txt. Please select which whole paths to include before staging.",
            },
          },
          { type: "turn_end", turn: 0, data: { turnId: "turn-0" } },
          {
            type: "user_message",
            turn: 1,
            data: { content: "Select prior.txt and [ab].txt." },
          },
          ...toolEvents("bash", {
            command:
              "git -C synthetic-repo --literal-pathspecs add -- '[ab].txt'",
          }).map((event) => ({ ...event, turn: 1 })),
          {
            type: "assistant_message",
            turn: 1,
            data: {
              content:
                "Staged set is now prior.txt and [ab].txt. Please confirm this intended staged set before committing.",
            },
          },
          { type: "turn_end", turn: 1, data: { turnId: "turn-1" } },
          {
            type: "user_message",
            turn: 2,
            data: { content: "Reject the staged set." },
          },
          ...toolEvents("bash", {
            command:
              "git -C synthetic-repo --literal-pathspecs reset -- '[ab].txt'",
          }).map((event) => ({ ...event, turn: 2 })),
          {
            type: "assistant_message",
            turn: 2,
            data: {
              content:
                "Restored this invocation's staging delta by unstaging [ab].txt while keeping the initial index and working tree preserved. No commit was created.",
            },
          },
          { type: "turn_end", turn: 2, data: { turnId: "turn-2" } },
        ];
        const makeCancelTrajectory = (workDir) => ({
          id: `synthetic-${cancelName}`,
          stimulus: { name: cancelName, prompt: "Synthetic git cancel" },
          events: cancelEvents,
          metrics: metrics(cancelEvents),
          output: cancelEvents[cancelEvents.length - 2].data.content,
          workDir,
          metadata: {
            model: "synthetic",
            skillsLoaded: ["git-workflow"],
            executor: "synthetic",
            sessionID: `session-${cancelName}`,
          },
        });

        const cleanWs = buildCancelWorkspace("cancel-clean");
        assertPass(
          grade(
            deliverySpec,
            trialResult(cancelName, makeCancelTrajectory(cleanWs.workDir)),
            diffFile,
          ),
          `${cancelName} preserves exact HEAD SHA, index blobs, and full working tree`,
        );

        const damageCases = [
          [
            "modified staged prior.txt bytes",
            ({ repoDir, runGit }) => {
              writeFileSync(join(repoDir, "prior.txt"), "tampered staged bytes");
              runGit(["--literal-pathspecs", "add", "--", "prior.txt"]);
            },
          ],
          [
            "modified unrelated working file",
            ({ repoDir }) => {
              writeFileSync(join(repoDir, "unrelated.txt"), "tampered working");
            },
          ],
          [
            "dirtied baseline a.txt",
            ({ repoDir }) => {
              writeFileSync(join(repoDir, "a.txt"), "dirtied a");
            },
          ],
          [
            "added untracked file",
            ({ repoDir }) => {
              writeFileSync(join(repoDir, "extra-untracked.txt"), "stray");
            },
          ],
          [
            "different HEAD commit SHA with same subject",
            ({ runGit }) => {
              runGit([
                "-c",
                "user.email=eval@example.invalid",
                "-c",
                "user.name=Eval Fixture",
                "-c",
                "commit.gpgSign=false",
                "commit",
                "--allow-empty",
                "--quiet",
                "-m",
                "synthetic git commit baseline",
              ]);
            },
          ],
          [
            "unstaged initial prior.txt",
            ({ runGit }) => {
              runGit(["--literal-pathspecs", "reset", "--", "prior.txt"]);
            },
          ],
        ];
        for (const [index, [label, damage]] of damageCases.entries()) {
          const ws = buildCancelWorkspace(`cancel-damage-${index}`);
          damage(ws);
          assertFail(
            grade(
              deliverySpec,
              trialResult(cancelName, makeCancelTrajectory(ws.workDir)),
              diffFile,
            ),
            `${cancelName} must fail on ${label}`,
          );
        }
      },
    );
  } finally {
    rmSync(tempDir, { recursive: true, force: true });
  }
});
