import { useQuery } from '@tanstack/react-query';
import { supabase } from './supabase';
import { q } from './api';
import type { Source, Stream, StreamSection, Topic } from './types';

export const useStreams = () => useQuery({
  queryKey: ['streams'],
  queryFn: () => q<Stream[]>(supabase.from('exam_streams').select('*').order('created_at', { ascending: false })),
});

export const useSources = () => useQuery({
  queryKey: ['sources'],
  queryFn: () => q<Source[]>(supabase.from('sources').select('*').order('created_at', { ascending: false }).limit(1000)),
});

export const useSections = (streamId?: string) => useQuery({
  queryKey: ['sections', streamId],
  enabled: !!streamId,
  queryFn: () => q<StreamSection[]>(supabase.from('stream_sections').select('*').eq('stream_id', streamId!).order('key')),
});

export const useTopics = (streamId?: string) => useQuery({
  queryKey: ['topics', streamId],
  enabled: !!streamId,
  queryFn: () => q<Topic[]>(supabase.from('syllabus_topics').select('*').eq('stream_id', streamId!).order('sort_order').order('created_at')),
});

export const sourceLabel = (s: Source) => `${s.is_synthetic ? '[SYNTHETIC] ' : ''}${s.title} — ${s.publisher} (${s.source_type})`;
