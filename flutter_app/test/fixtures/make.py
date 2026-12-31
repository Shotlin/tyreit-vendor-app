"""python test/fixtures/make.py : one sample of every list the backend sends a partner, built from
its openapi.json (every field filled; nullable ones also as null), for test/contract_test.dart."""
import json
from pathlib import Path

here = Path(__file__).resolve().parent
spec = json.loads((here.parents[3] / 'Tyre It Backend/contract/openapi.json').read_text(encoding='utf-8'))


def sample(s, nulls):
    if '$ref' in s:
        node = spec
        for part in s['$ref'].split('/')[1:]:
            node = node[part]
        return sample(node, nulls)
    for key in ('anyOf', 'oneOf'):
        if key in s:
            options = [o for o in s[key] if o.get('type') != 'null']
            return None if nulls and len(options) < len(s[key]) else sample(options[0], nulls)
    if 'const' in s:
        return s['const']
    kind = s.get('type')
    if isinstance(kind, list):
        if nulls and 'null' in kind:
            return None
        kind = next(k for k in kind if k != 'null')
    if 'enum' in s:
        return next(v for v in s['enum'] if v is not None)
    if kind == 'object':
        return {k: sample(v, nulls) for k, v in s.get('properties', {}).items()}
    if kind == 'array':
        return [sample(s.get('items', {}), nulls)]
    if kind == 'integer' or kind == 'number':
        return 7
    if kind == 'boolean':
        return True
    if s.get('description', '').startswith('ISO 8601'):
        return '2027-01-04T10:00:00.000Z'
    if s.get('pattern', '').startswith('^\\d{4}-'):
        return '2027-01-04'
    return 'text'


paths = {
    'me': '/v1/partner/me', 'stock': '/v1/partner/stock', 'orders': '/v1/partner/orders', 'events': '/v1/partner/events',
    'settlements': '/v1/partner/settlements', 'tickets': '/v1/tickets', 'catalog': '/v1/partner/catalog', 'changes': '/v1/partner/change-requests', 'availability': '/v1/partner/availability', 'jobs': '/v1/partner/jobs', 'billsetup': '/v1/partner/bill-setup', 'config': '/v1/config',
}
out = {}
for name, path in paths.items():
    body = spec['paths'][path]['get']['responses']['200']['content']['application/json']['schema']
    out[name] = [sample(body, False), sample(body, True)]
(here / 'contract.json').write_text(json.dumps(out, indent=1), encoding='utf-8')
print('wrote', len(out), 'shapes')
