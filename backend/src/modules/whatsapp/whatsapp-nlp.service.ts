/**
 * Lightweight rule-based NLP for WhatsApp-style messages (EN/Hinglish patterns).
 * Replace with Indic-BERT / cloud NLP when scale requires.
 */

export type ParsedIntent =
  | { type: 'availability'; productQuery: string }
  | { type: 'order'; productQuery: string; quantity: number; unit?: string }
  | { type: 'unknown'; raw: string };

/** e.g. "Order 2 cartons Maggi", "buy 5 Maggi" */
const ORDER_RE =
  /^(?:order|buy|book|mangao|mangwa)\s+(\d+)\s+(?:carton|cartons|box|boxes|pcs|pieces|packet|packets|unit|units)?\s*(.+)$/i;
const ORDER_SIMPLE = /^(?:order|buy)\s+(\d+)\s+(.+)$/i;
const AVAIL_RE = /^(?:is|kya|available|hai|milega|milegi|stock)\s*(?:\?)?\s*(.+)$/i;
const SHORT_AVAIL = /^(.+)\s+(?:available|stock|hai)\??$/i;

export class WhatsappNlpService {
  parse(text: string): ParsedIntent {
    const t = text.trim().replace(/\s+/g, ' ');
    if (!t) return { type: 'unknown', raw: text };

    let orderMatch = t.match(ORDER_RE);
    if (!orderMatch) orderMatch = t.match(ORDER_SIMPLE);
    if (orderMatch) {
      let pq = orderMatch[2].trim();
      pq = pq.replace(/^(?:carton|cartons|box|boxes|pcs|pieces)\s+/i, '').trim();
      return {
        type: 'order',
        productQuery: pq,
        quantity: parseInt(orderMatch[1], 10),
      };
    }

    const altOrder = t.match(/^(\d+)\s*x?\s+(.+)$/i);
    if (altOrder && altOrder[1].length <= 4) {
      return {
        type: 'order',
        productQuery: altOrder[2].trim(),
        quantity: parseInt(altOrder[1], 10),
      };
    }

    const avail = t.match(AVAIL_RE);
    if (avail) {
      return { type: 'availability', productQuery: avail[1].trim() };
    }

    const short = t.match(SHORT_AVAIL);
    if (short) {
      return { type: 'availability', productQuery: short[1].trim() };
    }

    if (t.endsWith('?') || /\bavailable\b/i.test(t)) {
      return { type: 'availability', productQuery: t.replace(/\?/g, '').replace(/\bavailable\b/gi, '').trim() };
    }

    return { type: 'unknown', raw: t };
  }
}
