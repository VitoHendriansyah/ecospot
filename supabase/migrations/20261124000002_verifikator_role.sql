-- Run/commit this migration before the next migration uses the enum value.
alter type public.user_role add value if not exists 'verifikator';
