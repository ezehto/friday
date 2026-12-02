import type { ReactElement } from "react";
import { BlockBoundary } from "../blocks/BlockBoundary";
import { BlockRenderer, Unsupported } from "../blocks/BlockRenderer";
import { FIXED } from "../chrome/fixedText";
import { HudFrame } from "../chrome/HudFrame";
import type { WidgetEnvelope } from "../generated/types";
import { formatTime, isStale } from "../lib/format";

export function WidgetPanel(props: { envelope: WidgetEnvelope; now: string; timeZone?: string; headingLevel?: 2 | 3 | 4 }): ReactElement {
  const { envelope, now, timeZone } = props;
  const sample = envelope.source === "sample";
  const stamps = (
    <>
      {envelope.data_class === "work" && <span className="stamp stamp-work">{FIXED.stamps.work}</span>}
      {isStale(envelope.as_of, now) && <span className="stamp stamp-stale">{FIXED.stamps.stale}</span>}
    </>
  );
  const asOf = `${FIXED.stamps.asOf} ${formatTime(envelope.as_of, timeZone)}`;
  // The sample stamp text takes the source label's place, so it is not repeated as a chip.
  const kicker = sample ? FIXED.stamps.sample : String(envelope.source).toUpperCase();
  return (
    <div className="widget-panel" data-widget-id={envelope.widget_id}>
      <HudFrame title={envelope.title} kicker={kicker} meta={asOf} stamps={stamps} headingLevel={props.headingLevel}>
        {Array.isArray(envelope.blocks) ? (
          envelope.blocks.map((block, i) => (
            <BlockBoundary key={i}>
              <BlockRenderer block={block} />
            </BlockBoundary>
          ))
        ) : (
          <Unsupported />
        )}
      </HudFrame>
    </div>
  );
}
