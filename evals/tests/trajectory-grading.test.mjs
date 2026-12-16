// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  mkdtempSync,
  mkdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import test from "node:test";

const evalsDir = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const vallyBin = join(evalsDir, "node_modules", ".bin", "vally");
const baseSpec = join(evalsDir, "specs", "hve-base.eval.yaml");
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
      input: `${JSON.stringify(record)}\n`,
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
  } finally {
    rmSync(tempDir, { recursive: true, force: true });
  }
});
