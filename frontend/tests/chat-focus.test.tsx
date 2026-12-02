import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, test, vi } from "vitest";
import { ChatLine } from "../src/chrome/ChatLine";
import { FIXED } from "../src/chrome/fixedText";
import { initialState } from "../src/store";
import type { SessionTransport } from "../src/transport/types";

const act: SessionTransport["act"] = async () => ({ ok: false, preview: true, message: FIXED.previewResult });

test("opening the chat moves focus into its input and tells the page it is open", async () => {
  const user = userEvent.setup();
  const onOpenChange = vi.fn();
  render(<ChatLine state={initialState} request={null} onAct={act} onOpenChange={onOpenChange} />);
  await user.click(screen.getByRole("button", { name: FIXED.chat.open }));
  expect(document.activeElement).toBe(screen.getByLabelText(FIXED.chat.input));
  expect(onOpenChange).toHaveBeenLastCalledWith(true);
});

test("Escape closes the chat, returns focus to the toggle and reports closed", async () => {
  const user = userEvent.setup();
  const onOpenChange = vi.fn();
  render(<ChatLine state={initialState} request={null} onAct={act} onOpenChange={onOpenChange} />);
  await user.click(screen.getByRole("button", { name: FIXED.chat.open }));
  expect(document.activeElement).toBe(screen.getByLabelText(FIXED.chat.input));
  await user.keyboard("{Escape}");
  expect(document.activeElement).toBe(screen.getByRole("button", { name: FIXED.chat.open }));
  expect(onOpenChange).toHaveBeenLastCalledWith(false);
});

test("a chat that starts open does not steal focus", () => {
  render(<ChatLine state={initialState} request={null} onAct={act} defaultOpen />);
  expect(document.activeElement).toBe(document.body);
});
