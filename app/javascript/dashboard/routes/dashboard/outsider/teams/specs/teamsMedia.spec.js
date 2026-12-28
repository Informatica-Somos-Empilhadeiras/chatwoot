import { isMediaOnly, joinsAlbum, mediaOf, viewerItems } from '../teamsMedia';

const photo = index => ({
  index,
  kind: 'image',
  thumb_url: `/t/${index}`,
  full_url: `/f/${index}`,
});
const photos = count => Array.from({ length: count }, (_, i) => photo(i));
const msg = (id, extra = {}) => ({
  id,
  status: 'sent',
  sender_name: 'Ana',
  mine: false,
  content: '',
  sent_at: `2026-11-17T10:0${id}:00Z`,
  attachments: [photo(0)],
  ...extra,
});

describe('teamsMedia', () => {
  it('keeps only photos and videos with an address', () => {
    const message = msg(1, {
      attachments: [photo(0), { index: 1, kind: 'file', name: 'a.pdf' }],
    });
    expect(mediaOf(message).map(item => item.index)).toEqual([0]);
    expect(isMediaOnly(message)).toBe(false);
  });

  it('joins media-only messages from the same person within 3 minutes', () => {
    expect(joinsAlbum([msg(1)], msg(2))).toBe(true);
    expect(joinsAlbum([msg(1)], msg(5))).toBe(false);
    expect(joinsAlbum([msg(1)], msg(2, { sender_name: 'Bia' }))).toBe(false);
    expect(joinsAlbum([msg(1)], msg(2, { content: 'oi' }))).toBe(false);
    // vale o tempo desde a última, não desde a primeira
    expect(joinsAlbum([msg(1), msg(3)], msg(5))).toBe(true);
  });

  it('lets a full message open the album with its caption', () => {
    const full = msg(1, { attachments: photos(10), content: 'Entrega' });
    expect(joinsAlbum([full], msg(2))).toBe(true);
    const single = msg(1, { content: 'Entrega' });
    expect(joinsAlbum([single], msg(2))).toBe(false);
  });

  it('ignores the post quote that the channel repeats in every reply', () => {
    const quote = { post: true, sender: 'Ana', text: 'Entrega' };
    const reply = (id, extra) =>
      msg(id, { quote, reply_to_graph_id: 'p1', ...extra });
    const first = reply(1, { attachments: photos(10) });
    expect(joinsAlbum([first], reply(2))).toBe(true);
    expect(joinsAlbum([first], reply(2, { reply_to_graph_id: 'p2' }))).toBe(
      false
    );
    const answered = { ...quote, post: false };
    expect(joinsAlbum([first], reply(2, { quote: answered }))).toBe(false);
  });

  it('lists the viewer items oldest first with the message time', () => {
    const items = viewerItems([
      msg(1),
      msg(2, { attachments: [photo(0), photo(1)] }),
      msg(3, { deleted: true }),
    ]);
    expect(items.map(item => item.id)).toEqual(['t-1-0', 't-2-0', 't-2-1']);
    expect(items[0].data_url).toBe('/f/0');
    expect(items[1].created_at).toBeGreaterThan(items[0].created_at);
  });
});
