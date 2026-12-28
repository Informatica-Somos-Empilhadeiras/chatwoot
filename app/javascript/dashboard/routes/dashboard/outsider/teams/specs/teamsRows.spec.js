import { toRows } from '../teamsRows';

const photo = index => ({ index, kind: 'image', thumb_url: `/t/${index}` });
const photos = count => Array.from({ length: count }, (_, i) => photo(i));
const at = minute => `2026-11-17T10:${String(minute).padStart(2, '0')}:00Z`;
const msg = (id, extra = {}) => ({
  id,
  status: 'sent',
  sender_name: 'Ana',
  mine: false,
  content: 'oi',
  sent_at: at(id),
  attachments: [],
  ...extra,
});
const album = (id, extra) =>
  msg(id, { content: '', attachments: photos(10), ...extra });
const t = key => key;
const rowsOf = (messages, options = {}) => toRows(messages, { t, ...options });
const kinds = rows => rows.map(row => row.type);

describe('teamsRows', () => {
  it('opens each day with a separator and marks where the new ones start', () => {
    const messages = [
      msg(1, { sent_at: '2026-11-16T10:00:00Z' }),
      msg(2),
      msg(3, { sender_name: 'Bia' }),
    ];
    expect(kinds(rowsOf(messages, { firstNewId: 3 }))).toEqual([
      'day',
      'message',
      'day',
      'message',
      'new',
      'message',
    ]);
  });

  it('shows the name once and the photo at the end of a run', () => {
    const [, one, two, three] = rowsOf([
      msg(1),
      msg(2),
      msg(3, { sender_name: 'Bia' }),
    ]);
    expect([one.first, one.last]).toEqual([true, false]);
    expect([two.first, two.last]).toEqual([false, true]);
    expect([three.first, three.last]).toEqual([true, true]);
  });

  it('puts photos sent in a row in a single album', () => {
    const rows = rowsOf([album(1), album(2), album(3), msg(4)]);
    expect(kinds(rows)).toEqual(['day', 'message', 'message']);
    expect(rows[1].group.map(message => message.id)).toEqual([1, 2, 3]);
  });

  it('keeps the photos of one batch together and two batches apart', () => {
    const batchOf = new Map([
      [1, 'a'],
      [2, 'a'],
      [3, 'b'],
    ]);
    // 8 foram com a legenda e as 2 que falharam foram depois
    const first = album(1, { content: 'Entrega', attachments: photos(8) });
    const messages = [first, album(2, { attachments: photos(2) }), album(3)];
    const groups = rowsOf(messages, { batchOf })
      .filter(row => row.type === 'message')
      .map(row => row.group.map(message => message.id));
    expect(groups).toEqual([[1, 2], [3]]);
  });

  it('shows the quoted post once in a row of replies, and never inside it', () => {
    const quote = { post: true, sender: 'Bia', text: 'Entrega' };
    const reply = id => msg(id, { quote, reply_to_graph_id: 'p1' });
    const messages = [reply(1), reply(2), msg(3), reply(4)];
    const quotes = options =>
      rowsOf(messages, options)
        .slice(1)
        .map(row => !!row.quote);
    expect(quotes()).toEqual([true, false, false, true]);
    expect(quotes({ openPost: 'p1' })).toEqual([false, false, false, false]);
  });
});
