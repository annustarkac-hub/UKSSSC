-- Private bucket for official source documents (PDF notifications, papers, keys).
-- Files are evidence: only content staff can upload/read; nothing is public.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('source-documents', 'source-documents', false, 26214400,
        array['application/pdf', 'image/png', 'image/jpeg', 'text/csv'])
on conflict (id) do nothing;

create policy "source docs: staff read" on storage.objects for select to authenticated
  using (bucket_id = 'source-documents' and private.can_read_content());
create policy "source docs: content admin upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'source-documents' and private.can_edit_content());
-- No update/delete policy: evidence files are immutable (checksum recorded in `sources`).
