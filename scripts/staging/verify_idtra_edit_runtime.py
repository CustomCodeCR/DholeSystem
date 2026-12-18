#!/usr/bin/env python3
"""Read-only release verification. Never logs credentials, case payloads or personal data."""
import argparse
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

ENDPOINTS = {
    'staging': ('https://dhole.customcodecr.com', 'https://dhole-api.customcodecr.com'),
    'production': ('https://sistema.logisticacastrofallas.com', 'https://api.logisticacastrofallas.com'),
}

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def get_json(url, token=None):
    headers = {'Accept': 'application/json', 'Cache-Control': 'no-cache'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    try:
        with urllib.request.build_opener(NoRedirect()).open(urllib.request.Request(url, headers=headers), timeout=20) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as exc:
        return exc.code, None
    except (OSError, ValueError):
        return None, None


def require(condition, label):
    if not condition:
        raise RuntimeError(label)
    print('PASS: ' + label)


def verify(channel, web_version, ops_version, token=None, idtra='IDTRA13091', public_only=False, get=get_json):
    web, api = ENDPOINTS[channel]
    status, data = get(web + '/version.json')
    require(status == 200 and isinstance(data, dict) and data.get('version') == web_version and data.get('channel') == channel,
            'public Web version and channel')
    status, data = get(api + '/health')
    require(status == 200 and isinstance(data, dict) and data.get('status') == 'Healthy', 'API Gateway health')
    status, data = get(api + '/api/health/operations')
    require(status == 200 and isinstance(data, dict) and data.get('version') == ops_version and data.get('status') in ('Ready', 'Healthy'),
            'Operations version and readiness')
    if public_only:
        print('Public health only; authenticated IDTRA behavior not verified.')
        return
    require(bool(token), 'QA authorization available')
    route = api + '/api/operations/cases'
    status, data = get(route + '?' + urllib.parse.urlencode({'q': idtra, 'page': 1, 'pageSize': 25}), token)
    require(status == 200 and isinstance(data, dict), 'authenticated case listing')
    matches = [x for x in data.get('items', []) if isinstance(x, dict) and x.get('idtra') == idtra]
    require(len(matches) == 1, 'exact diagnostic IDTRA visible')
    case_id = str(uuid.UUID(matches[0]['id']))
    status, detail = get(route + '/' + case_id, token)
    require(status == 200 and isinstance(detail, dict) and detail.get('idtra') == idtra and isinstance(detail.get('version'), int),
            'authenticated case detail/version')
    status, context = get(route + '/' + case_id + '/edit-context', token)
    require(status == 200 and isinstance(context, dict) and context.get('caseId') == case_id
            and context.get('idtra') == idtra and context.get('canEditGeneral') is True
            and isinstance(context.get('itinerary'), dict) and isinstance(context.get('stages'), list),
            'general edit context and itinerary access')
    status, teams = get(route + '/' + case_id + '/associated-teams', token)
    require(status == 200 and isinstance(teams, dict) and teams.get('caseId') == case_id and isinstance(teams.get('teams'), list)
            and teams.get('canManage') is True, 'associated-team edit access')
    status, _ = get(route + '/' + case_id + '/associated-teams')
    require(status in (401, 403), 'anonymous team endpoint denied')
    print('Read-only authenticated checks passed; no case data modified.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--channel', choices=ENDPOINTS, default='staging')
    parser.add_argument('--web-version')
    parser.add_argument('--operations-version')
    parser.add_argument('--idtra', default='IDTRA13091')
    parser.add_argument('--public-only', action='store_true')
    args = parser.parse_args()
    manifest = json.loads((Path(__file__).resolve().parents[2] / 'release-manifest.json').read_text())
    versions = {x['component']: x['version'] for x in manifest['components']}
    verify(args.channel, args.web_version or versions['DholeWeb'], args.operations_version or versions['DholeOperationsService'],
           os.environ.get('DHOLE_IDTRA_QA_TOKEN'), args.idtra, args.public_only)


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, ValueError, KeyError, TypeError) as exc:
        print('FAIL: ' + str(exc), file=sys.stderr)
        sys.exit(1)
