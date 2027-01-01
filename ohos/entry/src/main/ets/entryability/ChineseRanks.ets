import { intl } from '@kit.LocalizationKit';

export function chineseRanks(words: string[]): number[] {
  const collator = new intl.Collator('zh-CN', { sensitivity: 'accent' });
  const indices = words.map((_word: string, index: number) => index);
  const compare = (a: number, b: number): number => collator.compare(words[a], words[b]);
  indices.sort(compare);
  const ranks = new Array<number>(words.length).fill(0);
  for (let i = 1; i < indices.length; i++) {
    const previous = indices[i - 1];
    const current = indices[i];
    ranks[current] = compare(current, previous) === 0 ? ranks[previous] : i;
  }
  return ranks;
}
