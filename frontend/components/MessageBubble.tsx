import type { ChatMessage } from "@/lib/types";

interface MessageBubbleProps {
  message: ChatMessage;
  streaming?: boolean;
}

/** A single chat message: user right / assistant left, with role label. */
export default function MessageBubble({
  message,
  streaming,
}: MessageBubbleProps) {
  const isUser = message.role === "user";

  return (
    <div
      className={`flex w-full gap-3 ${
        isUser ? "justify-end" : "justify-start"
      }`}
    >
      {!isUser && (
        <div className="mt-1 flex h-8 w-8 shrink-0 items-center justify-center rounded-lg bg-primary text-xs font-bold text-white shadow-sm">
          N
        </div>
      )}
      <div
        className={`max-w-[85%] rounded-2xl px-4 py-3 text-sm leading-relaxed shadow-sm sm:max-w-[70%] ${
          isUser
            ? "bg-primary text-white"
            : "border border-slate-200 bg-white text-ink"
        }`}
      >
        <p
          className={`whitespace-pre-wrap break-words ${
            streaming ? "streaming-cursor" : ""
          }`}
        >
          {message.content}
        </p>
      </div>
    </div>
  );
}
