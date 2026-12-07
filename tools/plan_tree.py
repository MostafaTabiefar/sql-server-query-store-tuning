"""
Print a SQL Server showplan (.sqlplan / Query Store XML / SHOWPLAN_XML output) as an indented operator tree.

Usage:
    python -I plan_tree.py <plan1.sqlplan> [plan2 ...]

Per statement: cost, est rows, DOP, memory grant (desired/granted/used), warnings, missing indexes,
QueryTimeStats/WaitStats (actual plans).
Per operator: physical/logical op, object.index, estimated rows / rows read / table cardinality, subtree cost,
execution mode, predicate (short), and actual rows/executions/elapsed/logical+physical reads when present.

Handles UTF-16 (SSMS-saved) and UTF-8 files, and text that has sqlcmd noise around <ShowPlanXML>.
"""
import re
import sys
import xml.etree.ElementTree as ET

P = '{http://schemas.microsoft.com/sqlserver/2004/07/showplan}'


def load(path):
    raw = open(path, 'rb').read()
    if raw[:2] in (b'\xff\xfe', b'\xfe\xff') or raw[1:2] == b'\x00':
        txt = raw.decode('utf-16')
    else:
        txt = raw.decode('utf-8-sig', 'ignore')
    m = re.search(r'<ShowPlanXML.*</ShowPlanXML>', txt, re.S)
    if m:
        txt = m.group(0)
    txt = re.sub(r'<\?xml[^>]*\?>', '', txt, count=1)
    return ET.fromstring(txt)


def short(s, n=120):
    return re.sub(r'\s+', ' ', s or '')[:n]


def op_object(relop):
    for ch in relop:
        if ch.tag == P + 'RelOp':
            continue
        o = ch.find('./' + P + 'Object')
        if o is not None:
            parts = [o.get('Database', ''), o.get('Schema', ''), o.get('Table', ''), o.get('Index', '')]
            return '.'.join(p.strip('[]') for p in parts if p)
    return ''


def op_predicate(relop):
    out = ''
    for ch in relop:
        if ch.tag == P + 'RelOp':
            continue
        if ch.find('./' + P + 'SeekPredicates') is not None or ch.find('./' + P + 'SeekPredicateNew') is not None:
            out += ' SEEK'
        pe = ch.find('./' + P + 'Predicate')
        if pe is not None:
            so = pe.find('.//' + P + 'ScalarOperator')
            if so is not None:
                out += ' PRED:' + short(so.get('ScalarString'))
        for tag in ('HashKeysBuild', 'HashKeysProbe'):
            hk = ch.find('./' + P + tag)
            if hk is not None:
                cols = [c.get('Column') for c in hk.iter(P + 'ColumnReference')]
                out += f' {tag}:{",".join(cols)}'
    return out


def op_actuals(relop):
    rt = relop.find(P + 'RunTimeInformation')
    if rt is None:
        return ''
    def s(attr):
        return sum(int(x.get(attr, 0) or 0) for x in rt)
    el = max((int(x.get('ActualElapsedms', 0) or 0) for x in rt), default=0)
    return (f' | ACT rows={s("ActualRows")} exec={s("ActualExecutions")} ms={el}'
            f' LR={s("ActualLogicalReads")} PR={s("ActualPhysicalReads") + s("ActualReadAheads")}'
            f' spillPages={s("ActualSpills") if any(x.get("ActualSpills") for x in rt) else 0}')


def walk(e, depth):
    for c in e:
        if c.tag == P + 'RelOp':
            a = c.attrib
            warn = c.find(P + 'Warnings')
            w = (' WARN:' + ','.join(x.tag.replace(P, '') for x in warn)) if warn is not None else ''
            print('  ' * depth + f"[{a['NodeId']}] {a['PhysicalOp']}/{a['LogicalOp']} {op_object(c)}"
                  f" est={a.get('EstimateRows')} read={a.get('EstimatedRowsRead', '')} card={a.get('TableCardinality', '')}"
                  f" sub={a.get('EstimatedTotalSubtreeCost')} {a.get('EstimatedExecutionMode', '')}"
                  f"{op_predicate(c)}{w}{op_actuals(c)}")
            walk(c, depth + 1)
        else:
            walk(c, depth)


def main(paths):
    for f in paths:
        r = load(f)
        print('#####', f)
        for st in r.iter(P + 'StmtSimple'):
            qp = st.find(P + 'QueryPlan')
            if qp is None:
                continue
            print(f"STMT cost={st.get('StatementSubTreeCost')} estRows={st.get('StatementEstRows')}"
                  f" DOP={qp.get('DegreeOfParallelism')} CE={st.get('CardinalityEstimationModelVersion')}"
                  f" | {short(st.get('StatementText'), 100)}")
            mg = qp.find(P + 'MemoryGrantInfo')
            if mg is not None:
                print('  MEM(KB) serialDesired=%s requested=%s granted=%s maxUsed=%s' % (
                    mg.get('SerialDesiredMemory'), mg.get('RequestedMemory'), mg.get('GrantedMemory'), mg.get('MaxUsedMemory')))
            qt = qp.find(P + 'QueryTimeStats')
            if qt is not None:
                print('  TIME', qt.attrib)
            ws = qp.find(P + 'WaitStats')
            if ws is not None:
                print('  WAITS', [(w.get('WaitType'), w.get('WaitTimeMs')) for w in ws][:6])
            w = qp.find(P + 'Warnings')
            if w is not None:
                print('  WARN', [(x.tag.replace(P, ''), short(x.get('Expression', ''), 70)) for x in w][:6])
            for mi in qp.iter(P + 'MissingIndexGroup'):
                for idx in mi.iter(P + 'MissingIndex'):
                    cols = {cg.get('Usage'): [c.get('Name') for c in cg] for cg in idx.iter(P + 'ColumnGroup')}
                    print('  MISSING impact=%s %s.%s.%s %s' % (mi.get('Impact'), idx.get('Database'), idx.get('Schema'), idx.get('Table'), cols))
            for si in qp.iter(P + 'StatisticsInfo'):
                print('  STATS %s.%s %s sampled=%s%% mods=%s updated=%s' % (
                    si.get('Schema'), si.get('Table'), si.get('Statistics'), si.get('SamplingPercent'),
                    si.get('ModificationCount'), si.get('LastUpdate')))
            walk(qp, 1)


if __name__ == '__main__':
    main(sys.argv[1:])
