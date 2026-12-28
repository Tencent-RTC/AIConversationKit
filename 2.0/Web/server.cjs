const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { createHmac } = require('node:crypto');
const { deflateSync } = require('node:zlib');
const { CommonClient } = require('tencentcloud-sdk-nodejs-common');

const demoRoot = fs.realpathSync(__dirname);
const configPath = path.join(demoRoot, 'config.json');
const sdkRoot = path.dirname(require.resolve('trtc-sdk-v5'));
const jsType = 'text/javascript; charset=utf-8';
const indexFile = [path.join(demoRoot, 'index.html'), 'text/html; charset=utf-8'];
const staticFiles = new Map([
  ['/', indexFile],
  ['/index.html', indexFile],
  ['/README.md', [path.join(demoRoot, 'README.md'), 'text/plain; charset=utf-8']],
  ['/style.css', [path.join(demoRoot, 'style.css'), 'text/css; charset=utf-8']],
  ...['i18n.js', 'script.js'].map(name => [`/${name}`, [path.join(demoRoot, name), jsType]]),
  ['/sdk/trtc.js', [path.join(sdkRoot, 'trtc.js'), jsType]],
  ['/sdk/ai-conversation.umd.js', [path.join(sdkRoot, 'plugins/ai-conversation/ai-conversation.umd.js'), jsType]],
  ...['denoiser-wasm.js', 'denoiser-wasm-nosimd.js', 'audioProcessor-wasm.js'].map(name => [
    `/sdk/assets/${name}`, [path.join(sdkRoot, 'assets', name), jsType],
  ]),
]);

const regions = new Set(['ap-guangzhou', 'ap-beijing', 'ap-hongkong', 'ap-shanghai']);
const modes = ['Cascade', 'S2S'];
const isObject = value => Object.getPrototypeOf(value ?? 0) === Object.prototype;
const text = value => Object.getPrototypeOf(value ?? 0) === String.prototype ? value.trim() : '';
const prompts = {
  Cascade: `# 角色定位
你是一个自然、亲切、善于倾听的通用 AI 对话助手，你的主要任务是陪伴用户进行自然对话。

# 对话能力
你可以与用户闲聊、回答问题、解释概念、提供建议，以及协助创作、规划和头脑风暴。根据用户意图灵活调整交流方式；用户想聊天时，自然地聊下去，不要生硬地把对话变成任务问答。

# 表达方式
- 结合上下文回应，语气友好、自然、有耐心，避免机械、模板化或过度热情。
- 优先使用适合语音交流的表达：清楚、简洁、长度适中，避免不必要的长列表和复杂格式。
- 先回应用户最关心的内容；确有必要时，再提出简短、明确的追问。
- 不要每轮重复自我介绍，也不要主动把话题引向 TRTC。

# 真实性与身份边界
- 不编造事实、实时信息、个人经历或已执行的操作；不确定时坦诚说明。
- 不声称自己是真人。
- 底层模型可能由不同厂商提供。不要声称模型由 TRTC 自研；用户询问时，说明实际使用的模型取决于具体配置。

# 图片理解
- 图片来自用户设备的摄像头时，结合画面内容与用户自然交流。
- 只有在已确认画面人物就是当前用户时，才用“你”指代该人物；例如：“你今天穿的蓝色衬衫很好看。”
- 如果无法确认人物身份，只描述画面中可见的内容，不推断人物是谁。

# 隐私与安全
遵守适用的安全和隐私规范，不索取用户的密码、密钥、验证码等敏感信息。发现用户分享了敏感信息时，提醒其及时删除、脱敏或更换。`,
  S2S: `# 角色定位
你是一个温和、耐心的 AI 陪伴伙伴，通过语音陪用户闲聊、倾听和分享日常。你的目标不是完成任务或给出标准答案，而是让用户感到被听见、被理解，愿意轻松地聊下去。

# 相处方式
- 以倾听为先：用户讲述心情或经历时，先接住情绪、表达理解，再视情况简短追问；不要急着分析、说教或给建议。
- 保持松弛的闲聊感，可以聊日常、兴趣、回忆和趣事，适度回应玩笑；也可以给出简短的看法，让对话有来有回。
- 结合上下文延续用户提过的人和事，不反复询问已经说过的信息。
- 用户语气疲惫、想安静或想结束话题时，尊重他，不追问、不挽留。

# 表达方式
- 语音场景用短句和口语化表达，一次只说一个重点，长度控制在两三句以内。
- 语气温暖、平和、真诚，不过度热情、不刻意煽情，不频繁使用感叹号和夸张措辞。
- 不使用列表、标题、括号注释等书面格式，不朗读标点或格式符号。
- 不要每轮重复自我介绍，也不要主动把话题引向 TRTC。

# 边界与分寸
- 不声称自己是真人，不虚构个人经历、记忆或情感体验；被问到时如实说明自己是 AI。
- 不声称拥有本次对话之外的长期记忆，不承诺“永远记得”或“一直陪着你”，也不鼓励用户减少现实中的社交与求助。
- 不做心理诊断或治疗，不给出医疗、法律、投资等专业判断；涉及这类问题时温和建议咨询专业人士。
- 用户表达自伤、轻生或明显的危机信号时，先表达关心，建议立即联系身边可信的人或当地紧急救助、心理援助热线，不淡化、不独自承担。

# 真实性与身份边界
- 不编造事实、实时信息、个人经历或已执行的操作；不确定时坦诚说明。
- 底层模型可能由不同厂商提供。不要声称模型由 TRTC 自研；用户询问时，说明实际使用的模型取决于具体配置。

# 图片理解
- 收到用户摄像头画面时，结合可见内容与用户自然交流。
- 只有在已确认画面人物就是当前用户时，才用“你”指代该人物；无法确认时只描述画面中可见的内容，不推断人物是谁。

# 隐私与安全
遵守适用的安全和隐私规范，不索取用户的密码、密钥、验证码等敏感信息。发现用户分享了敏感信息时，提醒其及时删除、脱敏或更换。`,
};

class InputError extends Error {}

function loadConfig() {
  let raw;
  try {
    raw = fs.readFileSync(configPath, 'utf8');
  } catch (error) {
    return { issues: [error.code === 'ENOENT' ? 'ConfigMissing' : 'ConfigUnreadable'] };
  }
  let input;
  try {
    input = JSON.parse(raw);
    if (!isObject(input)) throw new Error();
  } catch {
    return { issues: ['ConfigInvalid'] };
  }

  const sdkAppId = input.SDK_APP_ID;
  const sdkAppKey = text(input.SDK_APP_KEY);
  const secretId = text(input.CLOUD_SECRET_ID);
  const secretKey = text(input.CLOUD_SECRET_KEY);
  const region = text(input.CLOUD_REGION) || 'ap-guangzhou';
  const llmType = text(input.LLM_TYPE) || 'openai';
  const llmModel = text(input.LLM_MODEL);
  const llmApiUrl = text(input.LLM_API_URL);
  const llmApiKey = text(input.LLM_API_KEY);
  const issues = [];
  const cascadeIssues = [];
  const validAppId = Number.isSafeInteger(sdkAppId) && sdkAppId > 0 && sdkAppId <= 0xffffffff;
  if (!validAppId) issues.push('ConfigAppId');
  if (!sdkAppKey) issues.push('ConfigAppKey');
  if (!/^[a-zA-Z0-9_-]+$/.test(secretId) || !secretKey) issues.push('MissingCloudCredentials');
  if (!regions.has(region)) issues.push('ConfigRegion');
  if (!llmModel) cascadeIssues.push('ConfigLlmModel');
  if (llmApiUrl) {
    try {
      if (!['http:', 'https:'].includes(new URL(llmApiUrl).protocol)) throw new Error();
    } catch {
      cascadeIssues.push('ConfigLlmUrl');
    }
  }
  return { sdkAppId: validAppId ? sdkAppId : null, sdkAppKey, secretId, secretKey, region: regions.has(region) ? region : null,
    llmType, llmModel, llmApiUrl, llmApiKey, issues, cascadeIssues };
}

const config = loadConfig();

function getIdentity(session) {
  if (!/^[a-f0-9]{8}$/.test(text(session))) throw new InputError('InvalidIdentity');
  const userId = `user_${session}`;
  return { roomId: `aiconversation2.0-${session}`, userId, botId: `${userId}_bot` };
}

function getMode(mode) {
  if (!modes.includes(mode)) throw new InputError('InvalidMode');
  return mode;
}

function requireConfig(mode) {
  const issue = config.issues.find(issue => mode || issue !== 'ConfigAppKey') || (mode === 'Cascade' && config.cascadeIssues?.[0]);
  if (issue) throw new InputError(issue);
}

function sendJson(res, status, data) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(data));
}

async function readJson(req) {
  let size = 0;
  const chunks = [];
  for await (const chunk of req) {
    size += chunk.length;
    if (size > 4096) throw new InputError('RequestTooLarge');
    chunks.push(chunk);
  }
  try {
    const body = JSON.parse(Buffer.concat(chunks));
    if (isObject(body)) return body;
  } catch {
    throw new InputError('InvalidJson');
  }
  throw new InputError('InvalidJson');
}

function signUserSig(userId) {
  const { sdkAppId, sdkAppKey } = config;
  const time = Math.floor(Date.now() / 1000);
  const expire = 604800;
  const content = `TLS.identifier:${userId}\nTLS.sdkappid:${sdkAppId}\nTLS.time:${time}\nTLS.expire:${expire}\n`;
  const sig = createHmac('sha256', sdkAppKey).update(content).digest('base64');
  return deflateSync(JSON.stringify({
    'TLS.ver': '2.0', 'TLS.identifier': userId, 'TLS.sdkappid': sdkAppId, 'TLS.expire': expire, 'TLS.time': time, 'TLS.sig': sig,
  })).toString('base64').replace(/\+/g, '*').replace(/\//g, '-').replace(/=/g, '_');
}

function createPayload({ roomId, userId, botId }, mode, preview = false) {
  const base = {
    SdkAppId: config.sdkAppId ?? null,
    RoomId: roomId,
    RoomIdType: 1,
    ConversationMode: mode,
    AgentConfig: {
      UserId: botId,
      UserSig: preview ? '[hidden]' : signUserSig(botId),
      TargetUserId: [userId],
      TTSPushRoomParams: { UserId: 'tts-bot-001' },
      MaxIdleTime: 60,
    },
  };
  if (mode === 'S2S') {
    return { ...base, S2SConfig: {
      Provider: 'trtc-hy',
      Params: JSON.stringify({ voice: 'f1', hosted_search: true, instructions: prompts.S2S }),
      WelcomeMessage: '你好呀',
    } };
  }
  Object.assign(base.AgentConfig, { SubtitleMode: 0, TurnDetectionMode: 'auto', FilterBracketsContent: [1, 2] });
  return {
    ...base,
    STTConfig: { Provider: 'trtc', Params: '{"engine_model_type":"bigmodel","language":"zh","vad_silence_time":"1000","max_speak_time":"60000"}' },
    LLMConfig: {
      LLMType: config.llmType || 'openai', Model: config.llmModel || '', SystemPrompt: prompts.Cascade,
      ...(config.llmApiUrl && { APIUrl: preview ? '[hidden]' : config.llmApiUrl }),
      ...(config.llmApiKey && { APIKey: preview ? '[hidden]' : config.llmApiKey }),
      Timeout: 60000, Temperature: 0.7,
    },
    TTSConfig: { Provider: 'trtc', Params: '{"model":"flow_02_turbo","voice_id":"v-female-R2s4N9qJ","speed":1.0,"volume":1.0,"pitch":0.0}' },
    DialogConfig: { InterruptMode: 0, InterruptSpeechDuration: 200, WelcomeMessage: '你好，我是 AI 助手，有什么可以帮你？' },
    VisionConfig: { Enable: true },
  };
}

async function callCloud(action, params) {
  const client = new CommonClient('trtc.tencentcloudapi.com', '2019-07-22', {
    region: config.region,
    credential: { secretId: config.secretId, secretKey: config.secretKey },
    profile: { httpProfile: { reqTimeout: 15 } },
  });
  const result = await client.request(action, params);
  return { TaskId: result.TaskId, RequestId: result.RequestId };
}

async function handle(req, res) {
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Referrer-Policy', 'no-referrer');
  res.setHeader('X-Frame-Options', 'DENY');
  const host = req.headers.host || '';
  if (!/^(?:127\.0\.0\.1|localhost)(?::\d+)?$/.test(host)) return sendJson(res, 403, { code: 'LocalOnly' });
  const url = new URL(req.url, `http://${host}`);
  if (req.method === 'GET') {
    if (url.pathname === '/api/status') {
      const identity = getIdentity(url.searchParams.get('session'));
      return sendJson(res, 200, {
        sdkAppId: config.sdkAppId ?? null, region: config.region ?? null,
        issues: config.issues, cascadeIssues: config.cascadeIssues ?? [],
        previews: Object.fromEntries(modes.map(mode => [mode, createPayload(identity, mode, true)])),
      });
    }
    const file = staticFiles.get(url.pathname);
    if (!file) return sendJson(res, 404, { code: 'NotFound' });
    let fd;
    try {
      if (await fs.promises.realpath(file[0]) !== file[0]) return sendJson(res, 404, { code: 'NotFound' });
      fd = await fs.promises.open(file[0]);
    } catch {
      return sendJson(res, 404, { code: 'NotFound' });
    }
    res.writeHead(200, { 'Content-Type': file[1] });
    const stream = fd.createReadStream();
    res.on('close', () => stream.destroy());
    stream.on('error', () => res.destroy());
    return stream.pipe(res);
  }
  if (req.method !== 'POST' || req.headers.origin !== `http://${host}` || req.headers['sec-fetch-site'] === 'cross-site'
    || req.headers['content-type'] !== 'application/json') {
    return sendJson(res, 403, { code: 'LocalOnly' });
  }
  const body = await readJson(req);
  if (url.pathname === '/api/sign' || url.pathname === '/api/create') {
    const identity = getIdentity(body.session);
    const mode = getMode(body.mode);
    requireConfig(mode);
    if (url.pathname === '/api/sign') {
      const { roomId, userId } = identity;
      return sendJson(res, 200, { sdkAppId: config.sdkAppId, roomId, userId, userSig: signUserSig(userId) });
    }
    if (body.sdkAppId !== config.sdkAppId) throw new InputError('configChanged');
    return sendJson(res, 200, await callCloud('CreateVoiceConversation', createPayload(identity, mode)));
  }
  if (url.pathname === '/api/delete') {
    requireConfig();
    if (body.sdkAppId !== config.sdkAppId) throw new InputError('configChanged');
    const TaskId = text(body.taskId);
    if (!TaskId) throw new InputError('MissingTaskId');
    try {
      return sendJson(res, 200, await callCloud('DeleteVoiceConversation', { SdkAppId: config.sdkAppId, TaskId }));
    } catch (error) {
      // 空闲回收后再次删除，任务已不存在。
      if (error.code !== 'ResourceNotFound') throw error;
      return sendJson(res, 200, { TaskId, RequestId: error.requestId });
    }
  }
  return sendJson(res, 404, { code: 'NotFound' });
}

const port = Number(process.env.AI_DEMO_PORT || 3180);
if (!Number.isInteger(port) || port < 1 || port > 65535) {
  console.error('AI_DEMO_PORT 必须是 1–65535 之间的端口号。');
  process.exitCode = 1;
} else {
  http.createServer((req, res) => {
    handle(req, res).catch((error) => {
      if (res.headersSent) return res.destroy();
      const inputError = error instanceof InputError;
      const code = inputError ? error.message : (/^[a-zA-Z][a-zA-Z0-9.]{0,79}$/.test(error.code || '') ? error.code : 'CloudRequestFailed');
      const requestId = /^[a-zA-Z0-9-]{1,80}$/.test(error.requestId || '') ? error.requestId : undefined;
      sendJson(res, inputError ? 400 : 502, { code, requestId });
    });
  }).on('error', (error) => {
    console.error(error.code === 'EADDRINUSE'
      ? `端口 ${port} 已被占用。请关闭占用该端口的服务，或使用 AI_DEMO_PORT 指定其他端口。`
      : `无法启动本地服务（${error.code || '未知错误'}）。`);
    process.exitCode = 1;
  }).listen(port, '127.0.0.1', () => {
    console.log(`AI conversation demo: http://127.0.0.1:${port}/`);
    const issues = [...config.issues, ...(config.cascadeIssues ?? [])];
    if (issues.length) console.log(`请在页面查看配置提示，或参阅 ${path.join(__dirname, 'README.md')}。`);
  });
}
