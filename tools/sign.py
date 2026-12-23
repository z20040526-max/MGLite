import hmac,hashlib,base64,time,random,string

APP_TYPE="mgapp"
PRIVATE_KEY="93721c4cc37640a29a1abf4e"
API_HOST="https://mp.ebanma.com"      # VehicleCoreConstant.getApiHost()
API_BASE="/app-mp"

def sign(path, timestamp, data, app_type=APP_TYPE, key=PRIVATE_KEY):
    """复刻 SignUtils.sign(appType, path, timestamp, data, privateKey)
       -> hmacSign(ArrayList[data, path, timestamp] + appType, sorted, key)"""
    vals=[data, path, timestamp, app_type]
    vals.sort()
    msg="".join(vals).encode("utf-8")
    dig=hmac.new(key.encode("utf-8"), msg, hashlib.sha256).digest()
    return base64.b64encode(dig).decode("utf-8").replace("\n","")

def headers(path, data=""):
    ts=str(int(time.time()*1000))
    return {
        "timestamp": ts,
        "app-type": APP_TYPE,
        "sign": sign(path, ts, data),
    }
