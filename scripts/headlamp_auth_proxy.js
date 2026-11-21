#!/usr/bin/env node
// Local reverse proxy in front of `kubectl port-forward svc/headlamp` that injects
// `Authorization: Bearer <token>` into every request (incl. websocket upgrades), so the
// Headlamp UI is authenticated without pasting the token. Started by open_headlamp.sh.
//
// The port-forward runs as a child process; the proxy exits when it dies (and vice versa).
//
// Since the injected token is cluster-admin, only same-origin requests to localhost are
// proxied: Host/Origin/Sec-Fetch-Site checks keep other websites open in the browser
// (incl. DNS-rebinding pages) from using it. Any localhost port is accepted as Host, since
// VS Code port forwarding may expose LISTEN_PORT on a different host port (e.g. 8480 -> 8481).
//
// Env vars:
//   HEADLAMP_TOKEN — bearer token (required; passed via env to keep it out of `ps`)
//   LISTEN_PORT    — local port to listen on (127.0.0.1)
//   NAMESPACE      — headlamp namespace (default: headlamp)
//   PROXY_ID       — value of the X-Headlamp-Auth-Proxy response header, used by
//                    open_headlamp.sh to detect a reusable proxy (default: 1)
'use strict';
const http = require('http');
const net = require('net');
const { spawn } = require('child_process');

const token = process.env.HEADLAMP_TOKEN;
const listenPort = Number(process.env.LISTEN_PORT);
const namespace = process.env.NAMESPACE || 'headlamp';
if (!token || !listenPort) {
    console.error('HEADLAMP_TOKEN and LISTEN_PORT are required');
    process.exit(1);
}
delete process.env.HEADLAMP_TOKEN;

const MARKER_HEADER = 'x-headlamp-auth-proxy';
const proxyId = process.env.PROXY_ID || '1';
const targetHost = '127.0.0.1';
const auth = `Bearer ${token}`;
const LOCAL_HOSTNAMES = new Set(['localhost', '127.0.0.1', '[::1]']);
let targetPort = 0;

function isLocalHost(host) {
    const m = /^(\[[^\]]+\]|[^:]+)(?::\d+)?$/.exec(host || '');
    return m !== null && LOCAL_HOSTNAMES.has(m[1].toLowerCase());
}

function isAllowed(req) {
    const host = req.headers.host;
    if (!isLocalHost(host)) return false;
    const origin = req.headers.origin;
    if (origin !== undefined && origin.toLowerCase() !== `http://${host}`.toLowerCase()) return false;
    const site = req.headers['sec-fetch-site'];
    return site === undefined || site === 'same-origin' || site === 'none';
}

const server = http.createServer((req, res) => {
    if (!isAllowed(req)) {
        res.writeHead(403, { 'content-type': 'text/plain' });
        return res.end('headlamp proxy: cross-origin request rejected\n');
    }
    const headers = { ...req.headers, authorization: auth };
    const upstream = http.request(
        { host: targetHost, port: targetPort, method: req.method, path: req.url, headers },
        (upRes) => {
            res.writeHead(upRes.statusCode, [...upRes.rawHeaders, MARKER_HEADER, proxyId]);
            upRes.pipe(res);
        },
    );
    upstream.on('error', (err) => {
        if (!res.headersSent) res.writeHead(502, { 'content-type': 'text/plain' });
        res.end(`headlamp proxy: upstream error: ${err.message}\n`);
    });
    req.pipe(upstream);
});

server.on('upgrade', (req, socket, head) => {
    if (!isAllowed(req)) {
        socket.end('HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n');
        return;
    }
    const upstream = net.connect(targetPort, targetHost, () => {
        const lines = [`${req.method} ${req.url} HTTP/${req.httpVersion}`];
        for (let i = 0; i < req.rawHeaders.length; i += 2) {
            if (req.rawHeaders[i].toLowerCase() !== 'authorization') {
                lines.push(`${req.rawHeaders[i]}: ${req.rawHeaders[i + 1]}`);
            }
        }
        lines.push(`Authorization: ${auth}`);
        upstream.write(lines.join('\r\n') + '\r\n\r\n');
        if (head && head.length) upstream.write(head);
        socket.pipe(upstream).pipe(socket);
    });
    const close = () => { socket.destroy(); upstream.destroy(); };
    upstream.on('error', close);
    socket.on('error', close);
});

// ':80' lets kubectl pick a free local port, parsed from its output
const pf = spawn('kubectl', ['-n', namespace, 'port-forward', 'svc/headlamp', ':80'],
    { stdio: ['ignore', 'pipe', 'inherit'] });
pf.stdout.on('data', (chunk) => {
    process.stdout.write(chunk);
    const m = /Forwarding from 127\.0\.0\.1:(\d+)/.exec(chunk.toString());
    if (m && !targetPort) {
        targetPort = Number(m[1]);
        server.listen(listenPort, '127.0.0.1', () => {
            console.log(`headlamp auth proxy: 127.0.0.1:${listenPort} -> ${targetHost}:${targetPort}`);
        });
    }
});
pf.on('exit', (code, signal) => {
    console.error(`kubectl port-forward exited (code=${code}, signal=${signal})`);
    process.exit(1);
});
server.on('error', (err) => {
    console.error(`headlamp auth proxy: ${err.message}`);
    pf.kill();
    process.exit(1);
});
for (const sig of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
    process.on(sig, () => { pf.kill(); process.exit(0); });
}
