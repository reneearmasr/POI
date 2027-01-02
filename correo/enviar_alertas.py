"""Envía a cada persona, en su correo personal, cuántos pendientes tiene en el POI.

Uso:  enviar_alertas.py contar   -> solo dice cuántos correos saldrían
      enviar_alertas.py enviar   -> envía
El registro de GitHub es público: aquí nunca se escriben correos, fichas ni errores del servidor con direcciones.
"""
import json, os, re, smtplib, ssl, sys, time, urllib.request
from email.message import EmailMessage
from html import escape
from pathlib import Path

PORTAL = 'https://reneearmasr.github.io/POI/'
TEXTOS = {
    'acceso': ('Solicitud de acceso por atender', 'Solicitudes de acceso por atender'),
    'cert_derivar': ('Certificación por derivar a OPP', 'Certificaciones por derivar a OPP'),
    'cert_revisar': ('Certificación por atender', 'Certificaciones por atender'),
    'cert_obs': ('Certificación observada', 'Certificaciones observadas'),
    'nmp_revisar': ('Nota de modificación por revisar', 'Notas de modificación por revisar'),
    'nmp_obs': ('Nota de modificación observada', 'Notas de modificación observadas'),
    'sm1_revisar': ('Ficha de avance físico por revisar', 'Fichas de avance físico por revisar'),
    'sm1_obs': ('Ficha de avance físico observada', 'Fichas de avance físico observadas'),
    'sm2_revisar': ('Reprogramación física por revisar', 'Reprogramaciones físicas por revisar'),
    'sm2_obs': ('Reprogramación física observada', 'Reprogramaciones físicas observadas'),
    'sm2_aplicar': ('Reprogramación por aplicar al PA 2', 'Reprogramaciones por aplicar al PA 2'),
    'pa3_dif': ('Actividad cuyo PA 3 no cuadra con el techo', 'Actividades cuyo PA 3 no cuadra con el techo'),
    'cmn_dif': ('Actividad cuyo PA 3 no cuadra con el CMN', 'Actividades cuyo PA 3 no cuadra con el CMN'),
    'sin_aoi': ('Actividad sin código AOI', 'Actividades sin código AOI'),
    'sf_conf': ('Sec_func por confirmar', 'Sec_func por confirmar'),
    'sin_meta': ('Actividad sin meta física', 'Actividades sin meta física'),
    'sin_ficha': ('Ficha PA 1 incompleta', 'Fichas PA 1 incompletas'),
}


def mensaje(persona, remite):
    lineas = [(g['n'], TEXTOS[g['k']][g['n'] != 1], g['u']) for g in persona['grupos'] if g['k'] in TEXTOS and g['n'] > 0]
    total = sum(n for n, _, _ in lineas)
    if not total:
        return None
    tienes = f'Tienes {total} pendiente{"" if total == 1 else "s"} en el POI'
    baja = f'{PORTAL}#baja={persona["ficha"]}'
    urge = lambda n, u: '' if not u else ' (atender primero)' if u == n else f' ({u} por atender primero)'
    m = EmailMessage()
    m['Subject'], m['From'], m['To'] = tienes, f'Portal POI ATU <{remite}>', persona['correo']
    m['Auto-Submitted'] = 'auto-generated'
    m['List-Unsubscribe'] = f'<{baja}>'
    m.set_content(f'{tienes}:\n\n' + '\n'.join(f'- {t}: {n}{urge(n, u)}' for n, t, u in lineas)
                  + f'\n\nIngresa para ver el detalle: {PORTAL}\n\nEste aviso es automático; no respondas a este correo.\nDejar de recibirlo: {baja}\n')
    filas = ''.join(f'<tr><td style="padding:8px 0;border-top:1px solid #d9e0e8">{escape(t)}<span style="color:#9a3412">{urge(n, u)}</span></td>'
                    f'<td style="padding:8px 0;border-top:1px solid #d9e0e8;text-align:right;font-weight:bold">{n}</td></tr>' for n, t, u in lineas)
    m.add_alternative(f'''<!doctype html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"></head><body style="margin:0;background:#f3f6fa;font-family:Arial,sans-serif;color:#1b2b41">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:24px 12px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:520px;background:#fff;border:1px solid #d9e0e8;border-radius:10px"><tr><td style="padding:24px">
<p style="margin:0 0 4px;font-size:13px;color:#54657a">Portal POI Multianual · ATU</p>
<h1 style="margin:0 0 16px;font-size:20px;color:#0b2a5b">{tienes}</h1>
<table width="100%" cellpadding="0" cellspacing="0" style="font-size:15px">{filas}</table>
<p style="margin:22px 0"><a href="{PORTAL}" style="background:#0b2a5b;color:#fff;text-decoration:none;padding:12px 20px;border-radius:8px;display:inline-block;font-size:15px">Ingresar al portal</a></p>
<p style="margin:0;font-size:12px;color:#54657a;line-height:1.5">Este aviso es automático; no respondas a este correo.<br><a href="{baja}" style="color:#54657a">Dejar de recibirlo</a></p>
</td></tr></table></td></tr></table></body></html>''', subtype='html')
    return m


def api(datos):
    cfg = (Path(__file__).parent.parent / 'config.js').read_text(encoding='utf-8')
    url, key = (re.search(rf"\b{k}\s*:\s*['\"]([^'\"]+)", cfg).group(1) for k in ('url', 'key'))
    url = os.environ.get('POI_URL_PRUEBA', url)
    r = urllib.request.Request(url + '/rest/v1/rpc/poi_correo', json.dumps({'p': {**datos, 'clave': os.environ['POI_CORREO_CLAVE']}}).encode(),
                               {'apikey': key, 'Content-Type': 'application/json'})
    with urllib.request.urlopen(r, timeout=60) as x:
        j = json.load(x)
    if not j.get('ok'):
        raise RuntimeError('La base no habilitó el envío.')
    return j


def conectar():
    host, puerto = os.environ['SMTP_HOST'], int(os.environ.get('SMTP_PUERTO') or 465)
    seguro = ssl.create_default_context()
    if puerto == 465:
        s = smtplib.SMTP_SSL(host, puerto, timeout=60, context=seguro)
    else:
        s = smtplib.SMTP(host, puerto, timeout=60)
        s.starttls(context=seguro)
    s.login(os.environ['SMTP_USUARIO'], os.environ['SMTP_CLAVE'])
    return s


def main(modo, conectar=conectar, pausa=1.0):
    remite = os.environ.get('SMTP_USUARIO', '')
    lista = [(p, m) for p in api({'op': 'lista'})['lista'] if (m := mensaje(p, remite))]
    print('Correos por enviar:', len(lista))
    if modo != 'enviar' or not lista:
        return 0
    s, bien, mal = conectar(), 0, 0
    try:
        for p, m in lista:
            try:
                s.send_message(m)
            except smtplib.SMTPServerDisconnected:
                raise
            except smtplib.SMTPException:
                mal += 1
                continue
            bien += 1
            api({'op': 'enviado', 'ficha': p['ficha']})  # si se repite el proceso hoy, no vuelve a salir
            time.sleep(pausa)
    finally:
        print('Enviados:', bien, '· no aceptados:', mal)
        try:
            s.quit()
        except smtplib.SMTPException:
            pass
    return 1 if mal else 0


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else 'contar'))
    except Exception as e:  # sin el detalle: puede traer direcciones
        print('No se completó el envío:', type(e).__name__)
        sys.exit(1)
