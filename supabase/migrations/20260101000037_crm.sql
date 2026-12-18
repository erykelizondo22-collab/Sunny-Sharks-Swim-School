-- Owner-only CRM: contacts (prospects, leads, families, partners) and an activity log.
-- Kept in its own tables, never exposed to anon/clients/instructors.
CREATE TABLE IF NOT EXISTS public.crm_contacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  kind text NOT NULL CHECK (kind IN ('prospect','lead','family','partner')),
  name text NOT NULL,
  org text,
  email text,
  phone text,
  city text,
  source text,
  stage text NOT NULL DEFAULT 'new',
  notes text,
  next_action text,
  next_action_date date,
  referred_by uuid REFERENCES public.crm_contacts(id) ON DELETE SET NULL,
  last_contacted_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.crm_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  contact_id uuid NOT NULL REFERENCES public.crm_contacts(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN ('note','email','call','stage')),
  body text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS crm_contacts_kind_stage_idx ON public.crm_contacts (kind, stage);
CREATE INDEX IF NOT EXISTS crm_contacts_next_action_idx ON public.crm_contacts (next_action_date) WHERE next_action_date IS NOT NULL;
CREATE INDEX IF NOT EXISTS crm_activities_contact_idx ON public.crm_activities (contact_id, created_at DESC);
CREATE INDEX IF NOT EXISTS crm_contacts_referred_by_idx ON public.crm_contacts (referred_by);

DROP TRIGGER IF EXISTS crm_contacts_updated_at ON public.crm_contacts;
CREATE TRIGGER crm_contacts_updated_at BEFORE UPDATE ON public.crm_contacts
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

ALTER TABLE public.crm_contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.crm_activities ENABLE ROW LEVEL SECURITY;
CREATE POLICY crm_contacts_owner ON public.crm_contacts FOR ALL TO authenticated
  USING (public.is_owner()) WITH CHECK (public.is_owner());
CREATE POLICY crm_activities_owner ON public.crm_activities FOR ALL TO authenticated
  USING (public.is_owner()) WITH CHECK (public.is_owner());
REVOKE ALL ON public.crm_contacts, public.crm_activities FROM anon, PUBLIC;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.crm_contacts, public.crm_activities TO authenticated;
