import type { ReactNode } from "react";
import { FIXED } from "./fixedText";

type HeadingLevel = 2 | 3 | 4;

export function HudFrame(props: { title: string; kicker?: string; meta?: ReactNode; stamps?: ReactNode; headingLevel?: HeadingLevel; children: ReactNode }) {
  const Heading = `h${props.headingLevel ?? 2}` as const;
  return (
    <section className="hud-frame" aria-label={props.title}>
      <span className="hud-bracket hud-bracket-tl" aria-hidden="true" />
      <span className="hud-bracket hud-bracket-tr" aria-hidden="true" />
      <span className="hud-bracket hud-bracket-bl" aria-hidden="true" />
      <span className="hud-bracket hud-bracket-br" aria-hidden="true" />
      <header className="hud-header">
        <div className="hud-titleline">
          <Heading className="label hud-title">{props.title}</Heading>
          {props.stamps ? <span className="label hud-stamps">{props.stamps}</span> : null}
        </div>
        {/* Shown above the title line (CSS order), after it in the DOM so the heading comes first. */}
        <div className="hud-top label">
          {props.kicker ? (
            <span className="hud-kicker">
              {props.kicker}
              <span aria-hidden="true"> {FIXED.kickerSeparator}</span>
            </span>
          ) : null}
          {props.meta ? <span className="hud-meta">{props.meta}</span> : null}
          <span className="hud-dots" aria-hidden="true" />
        </div>
      </header>
      <div className="hud-body">{props.children}</div>
    </section>
  );
}
