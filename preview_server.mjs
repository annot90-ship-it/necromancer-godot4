import http from 'node:http';

const html = `<!doctype html>
<html lang="ru">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>Necromancer — Godot 4.7</title>
    <style>
      body {
        margin: 0;
        min-height: 100vh;
        display: grid;
        place-items: center;
        background: #0b0d12;
        color: #e7e5e4;
        font-family: system-ui, -apple-system, sans-serif;
      }
      .card {
        max-width: 580px;
        padding: 28px 32px;
        border: 1px solid #292524;
        border-radius: 12px;
        background: #14171f;
      }
      h1 {
        margin: 0 0 12px;
        font-size: 22px;
        color: #fbbf24;
      }
      p, li {
        line-height: 1.55;
        color: #cbd5e1;
      }
      code {
        background: #1e293b;
        padding: 2px 6px;
        border-radius: 4px;
        color: #38bdf8;
      }
      ul {
        margin: 12px 0 0;
        padding-left: 20px;
      }
    </style>
  </head>
  <body>
    <main class="card">
      <h1>Necromancer — Godot 4.7 (GDScript)</h1>
      <p>
        Это нативная 3D RPG для игрового движка <strong>Godot 4.7</strong>.
        Откройте <code>project.godot</code> в Godot Editor и запустите <code>scenes/Main.tscn</code> (F5).
      </p>
      <ul>
        <li><strong>W / S</strong> — вперёд / назад, <strong>A / D</strong> — поворот (с ПКМ — стрейф), <strong>Shift</strong> — бег, <strong>Space</strong> — прыжок</li>
        <li><strong>1–5</strong> — призыв армии нежити (до 18 юнитов), <strong>Q / E / R / F</strong> — заклинания</li>
        <li><strong>N</strong> — дерево талантов, <strong>M</strong> — карта мира</li>
      </ul>
    </main>
  </body>
</html>`;

const server = http.createServer((_req, res) => {
  res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
  res.end(html);
});

server.listen(3000, '0.0.0.0', () => {
  console.log('Godot 4.7 preview server listening on http://0.0.0.0:3000');
});
