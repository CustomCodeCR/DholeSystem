#!/usr/bin/env python3
"""Dry-run by default. Set DHOLE_QUOTE_API and use an existing DHOLE_QUOTE_BEARER session."""
import argparse
from collections import Counter, defaultdict
import json
import os
import re
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener
from uuid import UUID


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def identity(value):
    match = re.fullmatch(r'(?:IDTRA)?(?:999\.)?([0-9]{1,12})', value.strip(), re.I)
    return int(match[1]) if match and int(match[1]) else None


def commercial_number(value):
    return re.sub(r'\s+REV\s*\d+$', '', value, flags=re.I).upper()


def records(value):
    return [item.strip() for item in (value or '').split(',') if item.strip()]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--reported', action='store_true', help='Assess the three reported references')
    parser.add_argument('--apply-staging', action='store_true', help='Submit recoverable links through Operations')
    parser.add_argument('--incident', nargs=2, type=UUID, metavar=('RATE_ID', 'CASE_ID'),
                        help='Verify QUO 727 REV 10 against the supplied RateId and CaseId')
    args = parser.parse_args()
    if args.incident and args.apply_staging:
        parser.error('El caso reportado solo admite dry-run.')
    base = os.environ.get('DHOLE_QUOTE_API', '').rstrip('/')
    token = os.environ.get('DHOLE_QUOTE_BEARER')
    origin = urlsplit(base)
    if (origin.scheme != 'https' and origin.hostname not in ('localhost', '127.0.0.1')
            or not origin.hostname or origin.username or origin.path or origin.query or origin.fragment):
        parser.error('Configure DHOLE_QUOTE_API con el origen del gateway.')
    if not token:
        parser.error('No hay una sesión existente en DHOLE_QUOTE_BEARER.')
    if args.apply_staging and not (origin.hostname in ('localhost', '127.0.0.1')
                                   or 'staging' in origin.hostname.split('.')
                                   or origin.hostname.startswith('staging-')):
        parser.error('El modo apply requiere un gateway identificado como staging.')

    opener = build_opener(NoRedirect)

    def request(path, data=None, **query):
        url = base + '/api/' + path + ('?' + urlencode(query) if query else '')
        with opener.open(Request(url, data=json.dumps(data).encode() if data is not None else None,
                                 headers={'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json'}),
                         timeout=20) as response:
            payload = json.load(response)
            return payload.get('data', payload) if isinstance(payload, dict) else payload

    incident_rate, incident_case = map(str, args.incident or ('', ''))
    reported = {'QUO-00000-001023': 'IDTRA13076',
                'QUO-00000-000727': 'IDTRA999.12964',
                'QUO-00000-000822': 'IDTRA999.12992'} if args.reported else {}
    if args.incident:
        reported = {'QUO-00000-000727': 'IDTRA999.12964'}
    report = []

    def add(quote, reference, result):
        report.append({'quo': quote, 'idtra': reference, 'result': result})

    def failure(error):
        if isinstance(error, HTTPError):
            if error.code in (401, 403):
                return 'ACCESS_DENIED'
            if error.code == 409:
                return 'CONFLICT'
            return f'INTEGRATION_HTTP_{error.code}'
        return 'INTEGRATION_ERROR'

    try:
        rates = []
        page = 1
        while True:
            batch = request('pricing/rates', status='AcceptedByClient', pageNumber=page, pageSize=50)
            rates.extend(batch['items'])
            if page * batch.get('pageSize', 50) >= batch['totalCount'] or not batch['items']:
                break
            page += 1
    except (URLError, TimeoutError, ValueError, KeyError) as error:
        print(json.dumps({'counts': {'referencesAnalyzed': 0, failure(error): 1}, 'references': []}, indent=2))
        return 2

    by_idtra = defaultdict(set)
    for rate in rates:
        for reference in (*records(rate.get('idtraNumber')), *records(rate.get('operationalIdtraNumber')),
                          *records(rate.get('confirmedOperationsIdtras'))):
            number = identity(reference)
            if number and rate.get('quoNumber'):
                by_idtra[number].add(commercial_number(rate['quoNumber']))

    seen = set()
    for rate in rates:
        if args.incident and rate['id'] != incident_rate:
            continue
        quote = rate.get('quoNumber')
        if not quote:
            continue
        commercial = commercial_number(quote)
        if reported and commercial not in reported:
            continue
        references = records(rate.get('operationalIdtraNumber') if rate.get('operationalIdtraOverride')
                             else rate.get('idtraNumber')) + records(rate.get('confirmedOperationsIdtras'))
        if reported:
            if not any(identity(ref) == identity(reported[commercial]) for ref in references):
                continue
            references = [reported[commercial]]
        confirmed = {identity(ref) for ref in records(rate.get('confirmedOperationsIdtras'))}
        for reference in references:
            number = identity(reference)
            key = (rate['id'], number or reference)
            if key in seen:
                continue
            seen.add(key)
            if not number or len(by_idtra[number]) > 1:
                add(quote, reference, 'AMBIGUOUS')
                continue
            if not rate.get('clientAccountId'):
                add(quote, reference, 'QUOTE_CUSTOMER_MISMATCH')
                continue
            try:
                # Pricing verifies selection and computes the mode from the same evidence used by its link worker.
                eligible = request('pricing/operations-quotes', search=rate['id'], accountId=rate['clientAccountId'])
                if len(eligible['items']) != 1 or eligible['items'][0]['id'] != rate['id']:
                    add(quote, reference, 'QUOTE_NOT_ELIGIBLE')
                    continue
                option = eligible['items'][0]
                mode = option['operationalModality']
                if args.incident and (option['revisionNumber'] != 10 or mode != 'FCL'):
                    add(quote, reference, 'QUOTE_REVISION_OR_MODALITY_MISMATCH')
                    continue
                result = request('operations/pricing/idtra-candidates', accountId=rate['clientAccountId'],
                                 modality=mode, rateId=rate['id'], q=reference, verify='true')
                state = result['state']
                case = result.get('candidate')
                if args.incident and case and case['id'] != incident_case:
                    add(quote, reference, 'CASE_ID_MISMATCH')
                    continue
                if state == 'ACCEPTED' and number in confirmed:
                    add(quote, reference, 'CONFIRMED')
                    continue
                if state not in ('IDTRA_UNLINKED', 'IDTRA_REPAIRABLE', 'ACCEPTED'):
                    add(quote, reference, state)
                    continue
                if args.apply_staging:
                    request(f"operations/cases/{case['id']}/quote-links",
                            dict(rateId=rate['id'], expectedVersion=case['version'], individual=True, reconcile=True))
                    add(quote, reference, 'SUBMITTED')
                else:
                    add(quote, reference, 'RECOVERABLE')
            except (URLError, TimeoutError, ValueError, KeyError) as error:
                add(quote, reference, failure(error))
    if reported:
        for quote, reference in reported.items():
            if not any(commercial_number(row['quo']) == quote
                       and identity(row['idtra']) == identity(reference) for row in report):
                add(quote, reference, 'QUOTE_REFERENCE_NOT_FOUND')

    print(json.dumps({'counts': {'referencesAnalyzed': len(report), **Counter(x['result'] for x in report)},
                      'references': report}, indent=2))
    return 2 if any(x['result'].startswith('INTEGRATION_') or x['result'] == 'ACCESS_DENIED' for x in report) else 0


if __name__ == '__main__':
    raise SystemExit(main())
