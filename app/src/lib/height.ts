/** 175 cm -> 5′9″. Rounds to whole inches first, so 182.9 cm is 6′0″, never 5′12″. */
export function feetInches(cm: number | null | undefined): string | null {
  if (!cm || cm <= 0) return null;
  const inches = Math.round(cm / 2.54);
  return `${Math.floor(inches / 12)}′${inches % 12}″`;
}
