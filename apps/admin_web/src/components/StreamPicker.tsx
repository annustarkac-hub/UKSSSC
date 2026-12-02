import { useSearchParams } from 'react-router-dom';
import { useStreams } from '../lib/queries';
import { Select } from './ui';

/** Stream selector persisted in the URL (?stream=...). */
export function useStreamParam(): [string, (id: string) => void] {
  const [params, setParams] = useSearchParams();
  const id = params.get('stream') ?? '';
  return [id, (v: string) => { const p = new URLSearchParams(params); if (v) p.set('stream', v); else p.delete('stream'); setParams(p, { replace: true }); }];
}

export function StreamPicker({ value, onChange }: { value: string; onChange: (id: string) => void }) {
  const streams = useStreams();
  return (
    <div className="max-w-md">
      <Select label="Exam stream" value={value} onChange={(e) => onChange(e.target.value)} placeholder="— select a stream —"
        options={(streams.data ?? []).map((s) => ({ value: s.id, label: `${s.is_synthetic ? '[SYNTHETIC] ' : ''}${s.name} (${s.status})` }))} />
    </div>
  );
}
