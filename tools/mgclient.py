import json, hmac, hashlib, base64, time, uuid, urllib.request, urllib.error

API_HOST = "https://capi-pv.saicmotor.com"
APP_TYPE = "mgapp"
PRIVATE_KEY = "93721c4cc37640a29a1abf4e"
BASE = "/app-mp"

def sign(path, ts, data, app_type=APP_TYPE, key=PRIVATE_KEY):
    vals = sorted([data, path, ts, app_type])
    dig = hmac.new(key.encode(), "".join(vals).encode(), hashlib.sha256).digest()
    return base64.b64encode(dig).decode().replace("\n", "")

def nonce():
    return PRIVATE_KEY + str(uuid.uuid4())

def request(path, payload=None, token=None, method="POST", raw=False):
    """path 形如 'user/2.0/findBoundVehicleList' —— 用于签名的 path 不含 /app-mp 前缀"""
    data_obj = dict(payload or {})
    data_obj["nonce"] = nonce()
    data_json = json.dumps(data_obj, separators=(",", ":"), ensure_ascii=False)
    ts = str(int(time.time() * 1000))
    headers = {
        "Content-Type": "application/json;charset=UTF-8",
        "timestamp": ts,
        "app-type": APP_TYPE,
        "sign": sign(path, ts, data_json),
        "brandCode": "2",
        "appId": "MG",
    }
    if token:
        headers["token"] = token
    url = API_HOST + BASE + "/" + path.lstrip("/")
    body = json.dumps({"data": data_json}, separators=(",", ":")).encode()
    req = urllib.request.Request(url, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            txt = r.read().decode("utf-8", "replace")
            return r.status, txt if raw else safe_json(txt)
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")
    except Exception as e:
        return -1, f"{type(e).__name__}: {e}"

def safe_json(t):
    try: return json.loads(t)
    except Exception: return t
