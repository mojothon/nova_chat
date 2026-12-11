"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import MessageBubble from "@/components/MessageBubble";
import MessageInput from "@/components/MessageInput";
import ModelSelect from "@/components/ModelSelect";
import { fetchModels, streamChat } from "@/lib/api";
import type { ChatMessage } from "@/lib/types";

const SUGGESTIONS = [
  "用一句话介绍你自己",
  "写一段 Python 快速排序",
  "解释什么是 BPE tokenizer",
  "用中文讲一个技术冷笑话",
];

export default function Home() {
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [models, setModels] = useState<string[]>([]);
  const [selectedModel, setSelectedModel] = useState<string>("");
  const [input, setInput] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const abortRef = useRef<AbortController | null>(null);
  const bottomRef = useRef<HTMLDivElement>(null);

  // Load the model list once on mount.  If the backend is unreachable we
  // still let the user chat; the backend picks its configured default.
  useEffect(() => {
    let cancelled = false;
    fetchModels()
      .then((res) => {
        if (cancelled) return;
        const ids = res.models.map((m) => m.id);
        setModels(ids);
        setSelectedModel(res.default ?? ids[0] ?? "");
      })
      .catch(() => {
        if (!cancelled) setSelectedModel("default");
      });
    return () => {
      cancelled = true;
    };
  }, []);

  // Keep the newest message in view.
  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: "smooth", block: "end" });
  }, [messages, loading, error]);

  const stop = useCallback(() => {
    abortRef.current?.abort();
  }, []);

  const clearChat = useCallback(() => {
    if (loading) stop();
    setMessages([]);
    setError(null);
  }, [loading, stop]);

  const send = useCallback(
    async (text?: string) => {
      const content = (text ?? input).trim();
      if (!content || loading) return;
      setInput("");
      setError(null);

      const history: ChatMessage[] = [
        ...messages,
        { role: "user", content },
      ];
      setMessages(history);
      setLoading(true);

      const controller = new AbortController();
      abortRef.current = controller;

      try {
        await streamChat(
          history,
          selectedModel || "default",
          (delta) => {
            // Append each SSE delta to the trailing assistant message.
            setMessages((prev) => {
              const next = [...prev];
              const last = next[next.length - 1];
              if (last && last.role === "assistant") {
                next[next.length - 1] = {
                  ...last,
                  content: last.content + delta,
                };
              } else {
                next.push({ role: "assistant", content: delta });
              }
              return next;
            });
          },
          controller.signal,
        );
      } catch (err) {
        // Keep the prompt in the composer on failure so it can be retried.
        setInput(content);
        if (!(err instanceof DOMException && err.name === "AbortError")) {
          setError(err instanceof Error ? err.message : String(err));
        }
      } finally {
        setLoading(false);
        abortRef.current = null;
      }
    },
    [input, loading, messages, selectedModel],
  );

  const lastAssistant =
    loading &&
    messages.length > 0 &&
    messages[messages.length - 1].role === "assistant";

  return (
    <div className="flex h-screen flex-col">
      {/* Header */}
      <header className="sticky top-0 z-10 border-b border-slate-200/70 bg-white/80 backdrop-blur">
        <div className="mx-auto flex h-14 w-full max-w-3xl items-center justify-between gap-2 px-4">
          <div className="flex min-w-0 items-center gap-2.5">
            <div className="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg bg-primary text-sm font-bold text-white shadow-sm">
              N
            </div>
            <div className="min-w-0 leading-tight">
              <h1 className="whitespace-nowrap text-sm font-semibold text-ink">
                Nova Chat
              </h1>
              <p className="hidden text-[11px] text-slate-500 sm:block">
                Mojo 后端 · Next.js 前端
              </p>
            </div>
          </div>
          <div className="flex items-center gap-2">
            <ModelSelect
              models={models}
              value={selectedModel}
              onChange={setSelectedModel}
              disabled={loading}
            />
            <button
              type="button"
              onClick={clearChat}
              disabled={messages.length === 0}
              aria-label="清空对话"
              className="flex h-8 w-8 cursor-pointer items-center justify-center rounded-lg text-slate-500 transition-colors hover:bg-slate-100 hover:text-ink focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary disabled:cursor-not-allowed disabled:opacity-40"
            >
              <svg
                width="16"
                height="16"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="2"
                strokeLinecap="round"
                strokeLinejoin="round"
                aria-hidden="true"
              >
                <path d="M3 6h18" />
                <path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6" />
                <path d="M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2" />
                <path d="M10 11v6" />
                <path d="M14 11v6" />
              </svg>
            </button>
          </div>
        </div>
      </header>

      {/* Message list */}
      <main className="flex-1 overflow-y-auto">
        <div className="mx-auto flex w-full max-w-3xl flex-col gap-4 px-4 py-6">
          {messages.length === 0 && !error ? (
            <div className="flex flex-1 flex-col items-center justify-center gap-6 py-24">
              <div className="text-center">
                <div className="mx-auto mb-3 flex h-14 w-14 items-center justify-center rounded-2xl bg-primary text-xl font-bold text-white shadow-lg shadow-primary/25">
                  N
                </div>
                <h2 className="text-lg font-semibold text-ink">
                  和 Nova 聊聊吧
                </h2>
                <p className="mt-1 text-sm text-slate-500">
                  {models.length > 0
                    ? `当前模型 ${selectedModel} · 由 Nova(Mojo)驱动`
                    : "未连接到后端,将以默认模型对话"}
                </p>
              </div>
              <div className="grid w-full max-w-md grid-cols-1 gap-2 sm:grid-cols-2">
                {SUGGESTIONS.map((s) => (
                  <button
                    key={s}
                    type="button"
                    onClick={() => send(s)}
                    disabled={loading}
                    className="cursor-pointer rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-left text-xs text-slate-600 shadow-sm transition-all hover:-translate-y-0.5 hover:border-primary/40 hover:text-primary focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary disabled:opacity-50"
                  >
                    {s}
                  </button>
                ))}
              </div>
            </div>
          ) : (
            messages.map((m, i) => (
              <MessageBubble
                key={i}
                message={m}
                streaming={lastAssistant && i === messages.length - 1}
              />
            ))
          )}

          {error && !loading && (
            <MessageBubble
              message={{
                role: "assistant",
                content: `请求失败:${error}`,
              }}
            />
          )}
          <div ref={bottomRef} />
        </div>
      </main>

      {/* Composer */}
      <footer className="border-t border-slate-200/70 bg-white/80 backdrop-blur">
        <div className="mx-auto w-full max-w-3xl px-4 py-3">
          <MessageInput
            value={input}
            onChange={setInput}
            onSend={() => send()}
            disabled={loading}
            onStop={stop}
          />
          <p className="mt-2 text-center text-[11px] text-slate-400">
            Nova Chat · Nova(Mojo)HTTP/2 后端 · 内容由所选模型生成
          </p>
        </div>
      </footer>
    </div>
  );
}
