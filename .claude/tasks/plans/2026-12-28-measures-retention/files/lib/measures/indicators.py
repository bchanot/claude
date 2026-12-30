"""Named indicators of the measures. Definitions live here, once."""
import collections

import prices

COST = '''
create temp table r as select * from (select *, row_number() over
 (partition by mid order by side desc, ts) rn from req) where rn=1;
create temp table t as select * from (select *, row_number() over
 (partition by tid order by side desc, ts) rn from tool) where rn=1;
create temp table cr as select *,
 price(model, speed, inp, cc5, cc1h, cr, out) k,
 case when advn>0 then price(advmodel, '', advin, advcc, 0, advcr,
 advout) else 0 end ka,
 inp+cr+cc5+cc1h ctx from r where scratch=0;
create index temp.icr on cr(sess, agent, ts);
create temp table tt as select * from t
 where exists (select 1 from cr b where b.sess=t.sess);'''


def prepare(c, table, pricer=prices.pricer):
    c.create_function('price', 7, pricer(table), deterministic=True)
    for q in COST.split(';'):
        if q.strip():
            c.execute(q)


def only_personal(c, ids):
    """Hide every session that touched anything but these projects."""
    c.execute('create temp table mine (proj text)')
    c.executemany('insert into mine values (?)', ((i,) for i in ids))
    c.execute('create temp table own as select sess from main.req group by '
              'sess having min(proj in (select proj from mine))=1')
    for t in ('req', 'tool', 'event', 'report'):
        c.execute(f'create temp view {t} as select * from main.{t} '
                  'where sess in (select sess from own)')


def union_hours(spans):
    total = end = 0
    for a, b in sorted(spans):
        if a > end:
            total, end = total + b - a, b
        elif b > end:
            total, end = total + b - end, b
    return total / 3600


def checked_runs(reports):
    """Verifier reports grouped into runs, a run ends on a CONFORME."""
    by, out = collections.defaultdict(list), []
    for r in reports:
        if r['at'] == 'verifier' and r['verdict'][:4] in ('CONF', 'ECAR'):
            by[r['sess']].append(r)
    for rows in by.values():
        cur = []
        for r in sorted(rows, key=lambda r: (r['t0'], r['agent'])):
            cur.append(r)
            if r['verdict'].startswith('CONF'):
                out.append(cur)
                cur = []
        out += [cur] if cur else []
    return out


class Window:
    """Indicators of the rows from a date on (epoch seconds)."""

    def __init__(self, c, lo=0):
        self.c, self.lo = c, lo
        self.w = f'ts>={float(lo)}'

    def one(self, q):
        return self.c.execute(q).fetchone()[0] or 0

    def volume(self):
        one, w = self.one, self.w
        return {
            'sessions': one(f'select count(distinct sess) from cr where {w}'),
            'jours_actifs': one("select count(distinct date(ts,'unixepoch'))"
                                f' from cr where {w}'),
            'agents': one('select count(distinct sess||agent) from cr '
                          f'where side=1 and {w}'),
            'requetes': one(f'select count(*) from cr where {w}'),
            'outils': one(f'select count(*) from tt where {w}'),
            'questions': one('select count(*) from tt where '
                             f"name='AskUserQuestion' and {w}"),
            'refus': one("select count(*) from tt where denial<>'' "
                         f'and {w}'),
            'compactions': one('select count(*) from (select distinct sess,'
                               f"ts from event where kind='compact' and {w})"),
            'routes': one("select count(*) from t where side=0 and name="
                          "'mcp__model-router__route' and cmd2 like "
                          f"'%|routed' and {w}")}

    def cost(self):
        one, w = self.one, self.w
        k = one(f'select sum(k) from cr where {w}')
        ka = one(f'select sum(ka) from cr where {w}')
        n, side = one(f'select count(*) from cr where {w}'), one(
            f'select sum(k) from cr where side=0 and {w}')
        total = k + ka
        return {
            'cout_notionnel': total, 'cout_hors_advisor': k,
            'cout_par_requete': total / n if n else 0,
            'part_advisor': ka / total if total else 0,
            'part_session_principale_hors_advisor':
                side / total if total else 0,
            'appels_advisor_factures':
                one(f'select sum(advn) from cr where {w}'),
            'requetes_sans_prix':
                one('select count(*) from cr where (k is null or ka is '
                    f'null) and {w}')}

    def context(self):
        one, w = self.one, self.w
        out = {'contexte_moyen_principal':
               one(f'select avg(ctx) from cr where side=0 and {w}')}
        for s, n in ((0, 'principal'), (1, 'agents')):
            out[f'cache_lu_{n}'] = one('select sum(cr)/sum(ctx) from cr '
                                       f'where side={s} and {w}')
        for t, n in (('general-purpose', 'generique'),
                     ('verifier', 'verificateur'),
                     ('plan-challenger', 'contradicteur')):
            out[f'depart_agent_{n}'] = one(
                'select avg(x) from (select (select ctx from cr b where '
                'b.sess=a.sess and b.agent=a.agent order by ts limit 1) x '
                f"from cr a where side=1 and atype='{t}' and {w} "
                'group by sess, agent)')
        return out

    def approvals(self):
        out = {}
        for s, n in ((1, 'agents'), (0, 'principal')):
            iv = self.c.execute(
                f'select ts, "end" from tt where side={s} and dsrc like '
                f"'user%' and name='Bash' and {self.w} and \"end\">ts"
            ).fetchall()
            out[f'approbations_{n}'] = len(iv)
            out[f'approbations_{n}_h_cumul'] = \
                sum(b - a for a, b in iv) / 3600
            out[f'approbations_{n}_h_horloge'] = union_hours(iv)
            out[f'approbations_{n}_plus_1h'] = \
                sum(b - a > 3600 for a, b in iv)
        return out

    def reports(self):
        cur = self.c.execute('select agent, sess, at, verdict, t0 from report '
                             'where t0 >= ?', (self.lo,))
        names = [d[0] for d in cur.description]
        return [dict(zip(names, r)) for r in cur]

    def quality(self):
        reps = self.reports()
        runs = checked_runs(reps)
        first = sum(len(x) == 1 and x[0]['verdict'].startswith('CONF')
                    for x in runs)
        n = len(runs)
        out = {'chantiers_verifies': n,
               'premiere_passe': first / n if n else 0,
               'passes_par_chantier': sum(map(len, runs)) / n if n else 0}
        for at, words in (('verifier', ('CONF', 'ECART')),
                          ('plan-challenger', ('SOLID', 'CONCERN', 'FATAL')),
                          ('security-auditor', ('PASS', 'BLOCK'))):
            for v in words:
                out[f'verdict_{at}_{v}'] = sum(
                    r['at'] == at and r['verdict'].startswith(v)
                    for r in reps)
        return out

    def all(self):
        o = {**self.volume(), **self.cost(), **self.context(),
             **self.approvals(), **self.quality()}
        n = o['chantiers_verifies']
        o['cout_par_chantier'] = o['cout_notionnel'] / n if n else 0
        o['cout_hors_advisor_par_chantier'] = \
            o['cout_hors_advisor'] / n if n else 0
        return {k: round(v, 6) if isinstance(v, float) else v
                for k, v in o.items()}


SPLITS = {'model': 'model', 'agent': "case when side=0 then 'principal' "
          'else atype end', 'skill': 'skill',
          'effort': "case when effort<>'' then effort else 'inconnu' end"}


def split(c, by, lo=0):
    """[(name, requests, cost, share, output, thinking)], dearest first."""
    rows = c.execute(
        f'select {SPLITS[by]}, count(*), total(k)+total(ka), total(out), '
        'total(think) from cr where ts>=? group by 1 order by 3 desc',
        (lo,)).fetchall()
    whole = sum(r[2] for r in rows) or 1
    return [(name, n, k, k / whole, out, think)
            for name, n, k, out, think in rows]


def without_price(c):
    return c.execute(
        'select model, speed, count(*) from cr where k is null group by 1, 2 '
        "union all select advmodel, 'advisor', count(*) from cr where ka is "
        'null group by 1').fetchall()
