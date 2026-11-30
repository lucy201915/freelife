-- consult_retainer_shapes_and_public_tags
-- Additive function update only.
-- Does not drop tables or columns, does not delete rows, does not change RLS,
-- and does not grant execute to any role beyond the existing public read ACL.
--
-- Publishing shapes (orders.package_id / create_order() are untouched):
--   consult   -> basic one_time only
--              OR basic + standard + premium, all billing_period = 'one_time'
--   package   -> basic + standard + premium, all billing_period = 'one_time'
--   retainer  -> basic monthly
--              OR basic monthly + optional standard one_time
--                (「首次單買試做」). Premium is not part of a retainer.
-- The optional trial uses the existing standard tier, so UNIQUE(service_id, tier),
-- orders.package_tier, and create_order() keep working. Deleting that trial row
-- is allowed while the service stays active; orders.package_id ON DELETE RESTRICT
-- still refuses the delete when an order references it.

-- 1) Publish guard ---------------------------------------------------------
-- CREATE OR REPLACE keeps the existing owner and the existing EXECUTE revoke
-- (public / anon / authenticated). No new GRANT.
create or replace function public.guard_service_publish()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  n_total      integer;
  n_monthly    integer;
  n_basic_once integer;
  n_std_once   integer;
  n_prem_once  integer;
  n_basic_month integer;
begin
  if new.status = 'active'
     and (tg_op = 'INSERT'
          or old.status is distinct from 'active'
          or old.service_type is distinct from new.service_type) then

    select count(*),
           count(*) filter (where sp.billing_period = 'monthly'),
           count(*) filter (where sp.tier = 'basic' and sp.billing_period = 'one_time'),
           count(*) filter (where sp.tier = 'standard' and sp.billing_period = 'one_time'),
           count(*) filter (where sp.tier = 'premium' and sp.billing_period = 'one_time'),
           count(*) filter (where sp.tier = 'basic' and sp.billing_period = 'monthly')
      into n_total, n_monthly, n_basic_once, n_std_once, n_prem_once, n_basic_month
      from public.service_packages as sp
     where sp.service_id = new.id;

    if new.service_type = 'retainer' then
      if not (
        (n_total = 1 and n_basic_month = 1)
        or (n_total = 2 and n_basic_month = 1 and n_std_once = 1)
      ) then
        raise exception 'retainer_package_shape' using errcode = '23514';
      end if;
    elsif new.service_type = 'consult' then
      if n_monthly > 0 then
        raise exception 'one_time_service_has_monthly_package' using errcode = '23514';
      end if;
      if not (
        (n_total = 1 and n_basic_once = 1)
        or (n_total = 3 and n_basic_once = 1 and n_std_once = 1 and n_prem_once = 1)
      ) then
        raise exception 'consult_needs_one_or_three_packages' using errcode = '23514';
      end if;
    else
      if n_monthly > 0 then
        raise exception 'one_time_service_has_monthly_package' using errcode = '23514';
      end if;
      if n_total <> 3 or n_basic_once <> 1 or n_std_once <> 1 or n_prem_once <> 1 then
        raise exception 'service_needs_three_packages' using errcode = '23514';
      end if;
    end if;

    if char_length(coalesce(new.description, '')) < 20 then
      raise exception 'service_description_required' using errcode = '23514';
    end if;
    if jsonb_array_length(coalesce(new.images, '[]'::jsonb)) < 1 then
      raise exception 'service_needs_cover' using errcode = '23514';
    end if;
    if exists (
      select 1 from public.service_packages as sp
       where sp.service_id = new.id
         and (sp.price <= 0 or sp.delivery_days < 1 or jsonb_array_length(sp.features) < 1)
    ) then
      raise exception 'service_package_incomplete' using errcode = '23514';
    end if;

    if not exists (
      select 1 from public.talent_profiles as t
       where t.user_id = new.talent_id and t.onboarded
    ) then
      raise exception 'talent_profile_not_onboarded' using errcode = '23514';
    end if;

    if new.published_at is null then
      new.published_at := now();
    end if;
  end if;
  return new;
end;
$$;

-- 2) Live package guard ----------------------------------------------------
-- Same signature, owner, and EXECUTE revoke as before. No new GRANT.
-- Active retainer may gain, edit, or drop the optional standard one_time trial.
-- The basic monthly row cannot be removed or retiered while the service is live.
-- Active consult / package rows stay one_time. A consult may not be left with
-- two packages; switching between one plan and three plans pauses first.
create or replace function public.guard_service_package()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  svc_status    text;
  svc_type      text;
  target        uuid;
  n_total       integer;
  n_monthly     integer;
  n_basic_once  integer;
  n_std_once    integer;
  n_prem_once   integer;
begin
  target := case when tg_op = 'DELETE' then old.service_id else new.service_id end;

  select s.status, s.service_type into svc_status, svc_type
    from public.services as s
   where s.id = target;

  if svc_status is distinct from 'active' then
    return case when tg_op = 'DELETE' then old else new end;
  end if;

  if tg_op = 'DELETE' then
    if svc_type = 'retainer'
       and old.tier = 'standard'
       and old.billing_period = 'one_time' then
      return old;
    end if;
    raise exception 'pause_service_before_removing_package' using errcode = '23514';
  end if;

  if tg_op = 'UPDATE' and new.service_id is distinct from old.service_id then
    raise exception 'package_cannot_move_service' using errcode = '23514';
  end if;

  if svc_type = 'retainer' then
    -- Read OLD only on UPDATE. INSERT has no OLD row.
    if tg_op = 'UPDATE'
       and old.tier = 'basic'
       and new.tier = 'basic'
       and new.billing_period = 'monthly' then
      return new;
    end if;
    if new.tier = 'standard' and new.billing_period = 'one_time' then
      if tg_op = 'UPDATE'
         and (old.tier is distinct from 'standard' or old.billing_period is distinct from 'one_time') then
        raise exception 'retainer_package_shape' using errcode = '23514';
      end if;
      if exists (
        select 1 from public.service_packages as sp
         where sp.service_id = new.service_id
           and sp.tier = 'premium'
      ) then
        raise exception 'retainer_package_shape' using errcode = '23514';
      end if;
      if not exists (
        select 1 from public.service_packages as sp
         where sp.service_id = new.service_id
           and sp.tier = 'basic'
           and sp.billing_period = 'monthly'
      ) then
        raise exception 'retainer_package_shape' using errcode = '23514';
      end if;
      return new;
    end if;
    raise exception 'retainer_package_shape' using errcode = '23514';
  end if;

  if new.billing_period is distinct from 'one_time' then
    raise exception 'one_time_service_has_monthly_package' using errcode = '23514';
  end if;

  if svc_type = 'consult' then
    if tg_op = 'INSERT' then
      select count(*),
             count(*) filter (where tier = 'basic' and billing_period = 'one_time'),
             count(*) filter (where tier = 'standard' and billing_period = 'one_time'),
             count(*) filter (where tier = 'premium' and billing_period = 'one_time'),
             count(*) filter (where billing_period = 'monthly')
        into n_total, n_basic_once, n_std_once, n_prem_once, n_monthly
        from (
          select sp.tier, sp.billing_period
            from public.service_packages as sp
           where sp.service_id = new.service_id
          union all
          select new.tier, new.billing_period
        ) as future;
    else
      select count(*),
             count(*) filter (where tier = 'basic' and billing_period = 'one_time'),
             count(*) filter (where tier = 'standard' and billing_period = 'one_time'),
             count(*) filter (where tier = 'premium' and billing_period = 'one_time'),
             count(*) filter (where billing_period = 'monthly')
        into n_total, n_basic_once, n_std_once, n_prem_once, n_monthly
        from (
          select sp.tier, sp.billing_period
            from public.service_packages as sp
           where sp.service_id = new.service_id
             and sp.id is distinct from old.id
          union all
          select new.tier, new.billing_period
        ) as future;
    end if;

    if n_monthly > 0
       or not (
         (n_total = 1 and n_basic_once = 1)
         or (n_total = 3 and n_basic_once = 1 and n_std_once = 1 and n_prem_once = 1)
       ) then
      raise exception 'consult_needs_one_or_three_packages' using errcode = '23514';
    end if;
  end if;

  return new;
end;
$$;

-- 3) list_public_services --------------------------------------------------
-- Return type changes, so the function is dropped and recreated in this
-- transaction. Grants are restored to the previous ACL only:
--   postgres (owner) + anon + authenticated.
-- Still returns only status = 'active'. Same SECURITY DEFINER, STABLE,
-- and search_path as the previous function.
drop function if exists public.list_public_services(text, text);

create function public.list_public_services(p_query text default ''::text, p_category text default ''::text)
returns table(
  id uuid, slug text, title text, category text, description text, images jsonb,
  availability boolean, talent_id uuid, talent_name text, talent_headline text,
  talent_location text, basic_price integer, avg_rating numeric, review_count integer,
  service_type text, price_period text, subcategory text, search_tags jsonb
)
language sql
stable security definer
set search_path to 'public'
as $function$
  select s.id, s.slug, s.title, s.category, s.description, s.images, s.availability,
         s.talent_id, p.name, t.headline, t.location,
         (select sp.price from public.service_packages as sp where sp.service_id = s.id and sp.tier = 'basic' limit 1),
         (select coalesce(avg(r.rating), 0) from public.service_reviews as r where r.service_id = s.id),
         (select count(*)::integer from public.service_reviews as r where r.service_id = s.id),
         s.service_type,
         coalesce((select sp.billing_period from public.service_packages as sp where sp.service_id = s.id and sp.tier = 'basic' limit 1), 'one_time'),
         coalesce(s.subcategory, ''),
         coalesce(s.search_tags, '[]'::jsonb)
  from public.services as s
  join public.profiles as p on p.id = s.talent_id
  join public.talent_profiles as t on t.user_id = s.talent_id
  where s.status = 'active'
    and (p_category is null or p_category = '' or s.category = p_category)
    and (
      p_query is null or p_query = ''
      or s.title ilike '%' || p_query || '%'
      or s.category ilike '%' || p_query || '%'
      or coalesce(s.subcategory, '') ilike '%' || p_query || '%'
      or p.name ilike '%' || p_query || '%'
      or coalesce(s.description, '') ilike '%' || p_query || '%'
      or coalesce(s.search_tags, '[]'::jsonb)::text ilike '%' || p_query || '%'
    )
  order by s.created_at desc;
$function$;

revoke all on function public.list_public_services(text, text) from public;
grant execute on function public.list_public_services(text, text) to anon, authenticated;

-- 4) get_public_service_page -----------------------------------------------
-- Returns jsonb, so CREATE OR REPLACE keeps the existing grants
-- (postgres owner, anon, authenticated). No GRANT statement is added.
-- Still returns a row only when status = 'active'.
create or replace function public.get_public_service_page(p_slug text)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  result jsonb;
begin
  select jsonb_build_object(
    'service', jsonb_build_object(
      'id', s.id,
      'slug', s.slug,
      'title', s.title,
      'category', s.category,
      'subcategory', coalesce(s.subcategory, ''),
      'search_tags', coalesce(s.search_tags, '[]'::jsonb),
      'description', s.description,
      'images', s.images,
      'availability', s.availability,
      'status', s.status,
      'service_type', s.service_type
    ),
    'talent', jsonb_build_object(
      'id', p.id,
      'name', p.name,
      'username', p.username,
      'headline', t.headline,
      'location', t.location,
      'languages', t.languages,
      'bio', t.bio,
      'skills', t.skills,
      'linkedin_url', t.linkedin_url
    ),
    'packages', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', sp.id,
        'tier', sp.tier,
        'name', sp.name,
        'summary', coalesce(sp.summary, ''),
        'billing_period', sp.billing_period,
        'price', sp.price,
        'delivery_days', sp.delivery_days,
        'revisions', sp.revisions,
        'features', sp.features
      ) order by case sp.tier when 'basic' then 1 when 'standard' then 2 else 3 end)
      from public.service_packages as sp where sp.service_id = s.id
    ), '[]'::jsonb),
    'faqs', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', f.id, 'question', f.question, 'answer', f.answer, 'sort', f.sort
      ) order by f.sort)
      from public.service_faqs as f where f.service_id = s.id
    ), '[]'::jsonb),
    'portfolios', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', pf.id, 'title', pf.title, 'summary', pf.summary, 'image_path', pf.image_path, 'sort', pf.sort
      ) order by pf.sort)
      from public.service_portfolios as pf where pf.service_id = s.id
    ), '[]'::jsonb),
    'reviews', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id, 'rating', r.rating, 'comment', r.comment,
        'reviewer_name', r.reviewer_name, 'created_at', r.created_at
      ) order by r.created_at desc)
      from public.service_reviews as r where r.service_id = s.id
    ), '[]'::jsonb),
    'stats', jsonb_build_object(
      'avg_rating', coalesce((select avg(r.rating) from public.service_reviews as r where r.service_id = s.id), 0),
      'review_count', coalesce((select count(*) from public.service_reviews as r where r.service_id = s.id), 0)
    ),
    'related', coalesce((
      select jsonb_agg(jsonb_build_object(
        'slug', rel.slug,
        'title', rel.title,
        'category', rel.category,
        'service_type', rel.service_type,
        'talent_name', rp.name,
        'basic_price', (select spp.price from public.service_packages as spp where spp.service_id = rel.id and spp.tier = 'basic' limit 1),
        'price_period', coalesce((select spp.billing_period from public.service_packages as spp where spp.service_id = rel.id and spp.tier = 'basic' limit 1), 'one_time')
      ))
      from (
        select rs.id, rs.slug, rs.title, rs.category, rs.talent_id, rs.service_type
        from public.services as rs
        where rs.status = 'active' and rs.slug <> p_slug
          and (rs.category = s.category or rs.talent_id = s.talent_id)
        order by rs.created_at desc
        limit 4
      ) as rel
      join public.profiles as rp on rp.id = rel.talent_id
    ), '[]'::jsonb)
  )
  into result
  from public.services as s
  join public.profiles as p on p.id = s.talent_id
  join public.talent_profiles as t on t.user_id = s.talent_id
  where s.slug = p_slug and s.status = 'active';

  return result;
end;
$function$;
