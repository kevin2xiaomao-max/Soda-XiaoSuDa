"""Stage Windows-only explicit SwiftData conformances in a NEW directory.
The canonical app keeps Apple's macros. Never run on an existing project.
"""
import argparse, re, shutil
from pathlib import Path
BASE = Path(__file__).resolve().parents[1]
counts = dict(Customer=6, TodoItem=7, Memo=5, LedgerEntry=12, RecurringRule=8, Delivery=10, ExpiryItem=5)
model = re.compile(r'^@Model\nfinal class (\w+) \{\n(.*?)(?=^    init\()',re.M|re.S)
field = re.compile(r'^    var (\w+): (\[?\w+\]?\??)(?: = (.*))?$',re.M)
query = re.compile(r'^    @Query(?:\((.*)\))?\s+private var (\w+): \[(\w+)\]',re.M)

def expand(m):
    name, body = m.groups()
    props = field.findall(body)
    if len(props)!=counts[name]: raise ValueError(name)
    meta, access = [], []
    for prop, typ, initial in props:
        key = '\\'+name+'.'+prop
        default = '([LedgerEntry]())' if initial=='[]' else initial or 'nil'
        info = 'nil'
        if name=='Customer' and prop=='entries':
            info = r'Schema.Relationship(deleteRule: .nullify, inverse: \LedgerEntry.customer)'
        meta.append(f'.init(name: "{prop}", keypath: {key}, defaultValue: {default}, metadata: {info})')
        access.append(f"""    var {prop}: {typ} {{
        get {{
            registrar.access(self, keyPath: {key})
            return self.getValue(forKey: {key})
        }}
        set {{
            registrar.withMutation(of: self, keyPath: {key}) {{
                self.setValue(forKey: {key}, to: newValue)
            }}
        }}
    }}""")
    metadata = ',\n        '.join(meta)
    return f"""final class {name}: SwiftData.PersistentModel {{
    private let registrar = Observation.ObservationRegistrar()
    var persistentBackingData: any SwiftData.BackingData<{name}>
    init(backingData: any SwiftData.BackingData<{name}>) {{
        self.persistentBackingData = backingData
    }}
    static var schemaMetadata: [Schema.PropertyMetadata] {{ [
        {metadata}
    ] }}
""" + '\n'.join(access)+'\n\n'

def stage(dst):
    dst.mkdir(parents=True,exist_ok=False)
    for n in ['Config','App','Tools','Extension']:
        shutil.copytree(BASE/n,dst/n)
    for f in [*BASE.glob('*.bat'),BASE/'Package.swift',BASE/'xcross_project.yaml']:
        shutil.copyfile(f,dst/f.name)
    models,queries=0,0
    for f in (dst/'App').glob('*.swift'):
        s=f.read_text(encoding='utf8')
        if not re.search(r'^(@Model|    @Query)',s,re.M) and '#Predicate' not in s: continue
        # Host FoundationMacros emits FoundationEssentials names absent in Darwin.
        for t,expr,fields in [
            ('TodoItem','$0.isDone == false',['isDone']),
            ('LedgerEntry','$0.isSettled == false && $0.isExpense == false',['isSettled','isExpense']),
            ('Delivery','$0.deliveredAt == nil',['deliveredAt'])
        ]:
            terms=[]
            for key in fields:
                rhs = 'PredicateExpressions.NilLiteral<Date>()' if key=='deliveredAt' else 'PredicateExpressions.Value(false)'
                terms.append(f'PredicateExpressions.build_Equal(lhs: PredicateExpressions.build_KeyPath(root: item, keyPath: \\{t}.{key}), rhs: {rhs})')
            term = terms[0] if len(terms)==1 else f'PredicateExpressions.build_Conjunction(lhs: {terms[0]}, rhs: {terms[1]})'
            s=s.replace(f'#Predicate<{t}> {{ {expr} }}', f'Predicate<{t}> {{ item in {term} }}')
        # Same half-open bounds as the date-range macro in ShopQuestionCard.
        s=s.replace('#Predicate<LedgerEntry> { $0.date >= lower && $0.date < upper }',
            r'Predicate<LedgerEntry> { item in PredicateExpressions.build_Conjunction(lhs: PredicateExpressions.build_Comparison(lhs: PredicateExpressions.build_KeyPath(root: item, keyPath: \LedgerEntry.date), rhs: PredicateExpressions.Value(lower), op: .greaterThanOrEqual), rhs: PredicateExpressions.build_Comparison(lhs: PredicateExpressions.build_KeyPath(root: item, keyPath: \LedgerEntry.date), rhs: PredicateExpressions.Value(upper), op: .lessThan)) }')
        s=s.replace('#Predicate<LedgerEntry> { $0.recurringKey == lookup }',
            r'Predicate<LedgerEntry> { item in PredicateExpressions.build_Equal(lhs: PredicateExpressions.build_KeyPath(root: item, keyPath: \LedgerEntry.recurringKey), rhs: PredicateExpressions.Value(lookup)) }')
        if '#Predicate' in s: raise ValueError(f)
        def init(m):
            return m[0]+'\n        self.persistentBackingData = Self.createBackingData()'
        s,n=model.subn(expand,s)
        if n:
            models+=n
            s='import Observation\n'+s
            s,k=re.subn(r'(?ms)^final class \w+: SwiftData.PersistentModel \{.*?^    init\(\n.*?^    \) \{',init,s)
            if k!=n: raise ValueError(f)
        def peer(m):
            args,prop,t=m.groups()
            return f'    private var _{prop} = Query<{t}, [{t}]>({args or ""})\n    private var {prop}: [{t}] {{ _{prop}.wrappedValue }}'
        s,q=query.subn(peer,s)
        queries+=q
        if re.search(r'^\s*@(Model|Relationship|Query)',s,re.M): raise ValueError(f)
        f.write_text(s,encoding='utf8')
    print('Models:',models,'Queries:',queries)
    # P1-02 removed the two unused queries from BriefSync. Match the exact input
    # inventory AND the generated declarations; never accept an incomplete transform.
    expected=sum(len(re.findall(r'^\s*@Query\b',p.read_text(encoding='utf8'),re.M)) for p in (BASE/'App').glob('*.swift'))
    if models!=7 or expected!=51 or queries!=expected: raise ValueError('unexpected schema/query count')
if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('out',type=Path)
    stage(p.parse_args().out)
