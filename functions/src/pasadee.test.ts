import { describe, expect, it } from "vitest";
import {
  PasadeeRequestError,
  PasadeeUpstreamError,
  buildTyphoonBody,
  isSecretConfigured,
  meanPoolHf,
  parseOpenAiEmbedding,
  parseTyphoonReply,
  validateChatRequest,
  validateEmbedRequest,
} from "./pasadee";

const user = { role: "user", content: "hi" };

describe("validateChatRequest", () => {
  it("accepts a minimal request and applies defaults", () => {
    const r = validateChatRequest({ messages: [user] });
    expect(r).toEqual({ messages: [user], maxTokens: 1024, temperature: 0.4 });
  });

  it("accepts explicit options and all roles", () => {
    const msgs = [{ role: "system", content: "s" }, user, { role: "assistant", content: "a" }];
    const r = validateChatRequest({ messages: msgs, maxTokens: 2048, temperature: 0 });
    expect(r.maxTokens).toBe(2048);
    expect(r.temperature).toBe(0);
    expect(r.messages).toHaveLength(3);
  });

  it.each([
    ["non-object", null],
    ["array data", []],
    ["missing messages", {}],
    ["empty messages", { messages: [] }],
    ["too many messages", { messages: Array(61).fill(user) }],
    ["non-object message", { messages: ["x"] }],
    ["bad role", { messages: [{ role: "tool", content: "x" }] }],
    ["empty content", { messages: [{ role: "user", content: "" }] }],
    ["non-string content", { messages: [{ role: "user", content: 5 }] }],
    ["long system", { messages: [{ role: "system", content: "x".repeat(12001) }, user] }],
    ["long user", { messages: [{ role: "user", content: "x".repeat(8001) }] }],
    ["no user message", { messages: [{ role: "system", content: "s" }] }],
    ["maxTokens 0", { messages: [user], maxTokens: 0 }],
    ["maxTokens 2049", { messages: [user], maxTokens: 2049 }],
    ["maxTokens float", { messages: [user], maxTokens: 1.5 }],
    ["temperature high", { messages: [user], temperature: 1.1 }],
    ["temperature negative", { messages: [user], temperature: -0.1 }],
    ["temperature string", { messages: [user], temperature: "0.5" }],
    ["temperature NaN", { messages: [user], temperature: NaN }],
  ])("rejects %s", (_n, data) => {
    expect(() => validateChatRequest(data)).toThrow(PasadeeRequestError);
  });

  it("rejects total content over 40000", () => {
    const m = Array.from({ length: 6 }, () => ({ role: "user", content: "x".repeat(7000) }));
    expect(() => validateChatRequest({ messages: m })).toThrow(/Total/);
  });
});

describe("buildTyphoonBody", () => {
  it("maps fields", () => {
    const body = buildTyphoonBody({ messages: [user as never], maxTokens: 5, temperature: 0.2 }, "m");
    expect(body).toEqual({ model: "m", messages: [user], max_tokens: 5, temperature: 0.2 });
  });
});

describe("parseTyphoonReply", () => {
  it("returns content", () => {
    expect(parseTyphoonReply({ choices: [{ message: { content: "สวัสดี" } }] })).toBe("สวัสดี");
  });
  it.each([null, {}, { choices: [] }, { choices: [{}] }, { choices: [{ message: { content: "  " } }] }])(
    "throws on %j",
    (j) => {
      expect(() => parseTyphoonReply(j)).toThrow(PasadeeUpstreamError);
    },
  );
});

describe("validateEmbedRequest", () => {
  it("trims text", () => {
    expect(validateEmbedRequest({ text: "  hi  ", backend: "openai" })).toEqual({
      text: "hi",
      backend: "openai",
    });
  });
  it.each([
    null,
    { backend: "openai" },
    { text: 3, backend: "openai" },
    { text: "   ", backend: "openai" },
    { text: "x".repeat(4001), backend: "openai" },
    { text: "x", backend: "other" },
    { text: "x" },
  ])("rejects %j", (d) => {
    expect(() => validateEmbedRequest(d)).toThrow(PasadeeRequestError);
  });
  it("accepts exactly 4000 chars", () => {
    expect(validateEmbedRequest({ text: "x".repeat(4000), backend: "wangchanberta" }).backend).toBe(
      "wangchanberta",
    );
  });
});

describe("meanPoolHf", () => {
  it("pools [seq, hidden]", () => {
    expect(meanPoolHf([[1, 2], [3, 4]])).toEqual([2, 3]);
  });
  it("pools [1, seq, hidden]", () => {
    expect(meanPoolHf([[[1, 2], [3, 4], [5, 6]]])).toEqual([3, 4]);
  });
  it.each([[null], [[]], ["x"], [[1, 2]], [[[]]], [[[[]]]], [[[1, 2], [3]]], [[[1, "a"]]]])(
    "throws on %j",
    (r) => {
      expect(() => meanPoolHf(r)).toThrow(PasadeeUpstreamError);
    },
  );
});

describe("parseOpenAiEmbedding", () => {
  it("returns the vector", () => {
    expect(parseOpenAiEmbedding({ data: [{ embedding: [0.1, 0.2] }] })).toEqual([0.1, 0.2]);
  });
  it.each([null, {}, { data: [] }, { data: [{}] }, { data: [{ embedding: [] }] }, { data: [{ embedding: ["a"] }] }])(
    "throws on %j",
    (j) => {
      expect(() => parseOpenAiEmbedding(j)).toThrow(PasadeeUpstreamError);
    },
  );
});

describe("isSecretConfigured", () => {
  it("handles sentinel and blanks", () => {
    expect(isSecretConfigured(undefined)).toBe(false);
    expect(isSecretConfigured("")).toBe(false);
    expect(isSecretConfigured("  \n")).toBe(false);
    expect(isSecretConfigured("unset")).toBe(false);
    expect(isSecretConfigured("unset\n")).toBe(false);
    expect(isSecretConfigured("sk-abc")).toBe(true);
  });
});
