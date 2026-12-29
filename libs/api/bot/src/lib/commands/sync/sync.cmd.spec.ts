import { mkdtempSync, readFileSync, writeFileSync } from 'fs';
import { tmpdir } from 'os';
import { join } from 'path';
import { SyncFeature } from './sync.cmd';

describe('registered members', () => {
  const setUp = async (saved: Record<string, string>) => {
    const dataPath = mkdtempSync(join(tmpdir(), 'members-'));
    const file = join(dataPath, 'members.json');
    writeFileSync(file, JSON.stringify(saved));

    const member = (id: string) => ({
      id,
      displayName: id,
      roles: { cache: [] },
    });
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const feature = new SyncFeature() as any;
    feature.config.dataPath = dataPath;
    feature.guild = {
      members: {
        fetch: async (id: string) => {
          if (id.startsWith('left')) throw new Error('Unknown Member');
          return member(id);
        },
      },
    };
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    let handler: any;
    feature.client = { on: (_: string, fn: unknown) => (handler = fn) };
    await feature.initRegisterCommand();

    const register = (rsn: string, id: string) =>
      handler({
        isChatInputCommand: () => true,
        commandName: 'register',
        deferReply: jest.fn(),
        editReply: jest.fn(),
        member: member(id),
        options: { getString: () => rsn, getUser: (): null => null },
      });
    const read = () => JSON.parse(readFileSync(file).toString());
    return { register, read };
  };

  beforeEach(() => {
    jest.spyOn(console, 'info').mockImplementation();
    jest.spyOn(console, 'warn').mockImplementation();
  });

  it('keeps everyone when someone has left the server', async () => {
    const { register, read } = await setUp({ a: '1', b: 'left', c: '3' });
    await register('d', '4');
    expect(read()).toEqual({ a: '1', b: 'left', c: '3', d: '4' });
  });

  it('lets an RSN move on from someone who left', async () => {
    const { register, read } = await setUp({ a: '1', b: 'left' });
    await register('b', '2');
    expect(read()).toEqual({ a: '1', b: '2' });
  });
});
