/** Client-side mirror of the server rule "section counts must sum to the pattern total". */
export function sectionSumProblem(total: number, rows: { question_count: number }[]): string | null {
  if (rows.length === 0) return null;
  const sum = rows.reduce((a, r) => a + r.question_count, 0);
  if (!Number.isFinite(total) || total <= 0) return 'Total questions must be a positive number.';
  return sum === total ? null : `Section questions add up to ${sum}, but the pattern total is ${total}. Approval will be refused.`;
}
