-- UNIBA Connect: email templates and sent-message history.
-- Google Workspace delivery is configured separately through Edge Functions.

begin;

create table if not exists public.email_templates (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  subject text not null check (length(trim(subject)) > 0),
  body text not null check (length(trim(body)) > 0),
  is_active boolean not null default true,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists email_templates_name_unique
  on public.email_templates (lower(name));

with admin_profile as (
  select id
  from public.profiles
  where role = 'admin' and approval_status = 'approved'
  order by created_at
  limit 1
)
insert into public.email_templates (name, subject, body, created_by)
select template.name, template.subject, template.body, admin_profile.id
from admin_profile
cross join (
  values
    (
      'UNIBA Introduction',
      'Introducing UNIBA and our product catalogue',
      E'Hello,\n\nWe would like to introduce UNIBA and share our product catalogue with you. Our team would be pleased to provide detailed product information and discuss your requirements.\n\nKind regards,\nUNIBA'
    ),
    (
      'Catalogue Follow-up',
      'Following up on the UNIBA catalogue',
      E'Hello,\n\nWe are following up regarding the UNIBA product catalogue. Please let us know which products are relevant to your business, and we will send the corresponding technical information.\n\nKind regards,\nUNIBA'
    ),
    (
      'Product Information',
      'UNIBA product information',
      E'Hello,\n\nThank you for your interest in UNIBA products. Please share the product codes or categories you would like to review, and our team will prepare the relevant information.\n\nKind regards,\nUNIBA'
    )
) as template(name, subject, body)
on conflict do nothing;

create table if not exists public.email_messages (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id),
  contact_id uuid not null references public.company_contacts(id),
  template_id uuid references public.email_templates(id),
  recipient_email text not null,
  subject text not null,
  body text not null,
  gmail_message_id text,
  sent_by uuid not null references public.profiles(id),
  sent_at timestamptz not null default now()
);

create index if not exists email_messages_sent_at_idx
  on public.email_messages (sent_at desc);

create index if not exists email_messages_company_idx
  on public.email_messages (company_id);

drop trigger if exists email_templates_set_updated_at on public.email_templates;
create trigger email_templates_set_updated_at
before update on public.email_templates
for each row execute function private.set_uniba_updated_at();

alter table public.email_templates enable row level security;
alter table public.email_messages enable row level security;

drop policy if exists email_templates_read_active_or_admin on public.email_templates;
create policy email_templates_read_active_or_admin
on public.email_templates for select to authenticated
using (
  private.is_uniba_approved()
  and (is_active or private.is_uniba_admin())
);

drop policy if exists email_templates_admin_manage on public.email_templates;
create policy email_templates_admin_manage
on public.email_templates for all to authenticated
using (private.is_uniba_admin())
with check (private.is_uniba_admin());

drop policy if exists email_messages_read_by_team on public.email_messages;
create policy email_messages_read_by_team
on public.email_messages for select to authenticated
using (private.is_uniba_approved());

grant select, insert, update, delete on public.email_templates to authenticated;
grant select on public.email_messages to authenticated;
revoke insert, update, delete on public.email_messages from authenticated;

notify pgrst, 'reload schema';

commit;
