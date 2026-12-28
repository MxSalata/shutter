import { TextInput } from '@mantine/core';
import { useState } from 'react';
import { parseList } from './profile';

/**
 * A list typed as text ("a@x.nhs.uk, b@x.nhs.uk"). What was typed is kept while it still reads as the stored list, so
 * a trailing comma or space survives the next render; a list changed elsewhere (discarded edits) shows as stored.
 */
export function ListInput({
  id,
  label,
  description,
  value,
  onList,
  error,
  parse = parseList,
}: {
  id: string;
  label: string;
  description?: string;
  value: string[];
  onList: (list: string[]) => void;
  error?: string;
  /** How the text is read: at commas and spaces, or at commas alone for names that hold spaces (`parseNames`). */
  parse?: (text: string) => string[];
}) {
  const [raw, setRaw] = useState(value.join(', '));
  const shown = JSON.stringify(parse(raw)) === JSON.stringify(value) ? raw : value.join(', ');
  return (
    <TextInput
      id={id}
      label={label}
      description={description}
      value={shown}
      onChange={(e) => {
        const v = e.currentTarget.value;
        setRaw(v);
        onList(parse(v));
      }}
      error={error}
    />
  );
}
