"""Saves what the public API of mastodon.social answers as fixtures, test/mastodon/fixtures/<name>.json.

It needs no account. Posts are looked for by what they hold, as Mastodon has no post for each kind of content:

  python3 tool/record/mastodon.py
"""
import json
import urllib.request
from pathlib import Path

API = 'https://mastodon.social/api/'
FOLDER = Path(__file__).parents[2] / 'test/mastodon/fixtures'


def get(path):
    request = urllib.request.Request(API + path, headers={'User-Agent': 'curl/8'})
    with urllib.request.urlopen(request, timeout=20) as response:
        return json.load(response)


def save(name, body):
    (FOLDER / f'{name}.json').write_text(json.dumps(body, ensure_ascii=False, indent=1) + '\n')
    print(name)


def media(kind):
    return lambda post: any(file['type'] == kind for file in post['media_attachments'])


KINDS = {
    'poll': lambda post: post['poll'],
    'link': lambda post: post['card'] and post['card']['image'] and not post['media_attachments'],
    'images': lambda post: media('image')(post) and len(post['media_attachments']) > 1,
    'video': media('video'),
    'gif': media('gifv'),
    'quote': lambda post: (post.get('quote') or {}).get('quoted_status'),
    'mention': lambda post: post['mentions'],
}

# The posts of Mastodon itself first, rather than those of anyone
number = get('v1/accounts/lookup?acct=Mastodon')['id']
posts = get(f'v1/accounts/{number}/statuses?limit=40&exclude_reblogs=true')
for tag in ('photography', 'gif', 'video', 'poll', 'mastodon'):
    posts += get(f'v1/timelines/tag/{tag}?limit=40')
for name, holds in KINDS.items():
    found = next((post for post in posts if not post['sensitive'] and holds(post)), None)
    save(name, found) if found else print(f'NOT FOUND {name}')

save('account', get('v1/accounts/lookup?acct=Mastodon'))
save('statuses', get(f'v1/accounts/{number}/statuses?limit=10'))
save('accounts', get(f'v1/accounts?id[]={number}&id[]=1'))
save('search', get('v2/search?q=mastodon&type=accounts&limit=3'))
save('trends', get('v1/trends/tags?limit=5'))
opened = next(post for post in get(f'v1/accounts/{number}/statuses?limit=20&exclude_reblogs=true') if post['replies_count'])
save('status', opened)
save('context', get(f'v1/statuses/{opened["id"]}/context'))
