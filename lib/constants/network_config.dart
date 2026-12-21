const casBaseUrl = 'https://ca.xzit.edu.cn/cas';
const casLoginPath = '/login';
const casPubKeyPath = '/v2/getPubKey';
const casRestPath = '/v1/tickets';

const imBaseUrl = 'http://ca.xzit.edu.cn:81/im';
const findPwdUrl = '$imBaseUrl/V3/securitycenter/findPwd/';

const jwHost = 'jwglxt.xzit.edu.cn';
const jwBaseUrl = 'https://$jwHost/jwglxt';
const jwSsoUrl = 'https://$jwHost/sso/zfiotlogin';
// CAS matches this registered identifier literally. Send tickets over HTTPS.
const jwCasServiceUrl = 'http://$jwHost/sso/zfiotlogin';

const myuBaseUrl = 'https://myu.xzit.edu.cn';

const aggBaseUrl8080 = 'http://pgzlbz.xzit.edu.cn:8080';
const aggBaseUrl8070 = 'http://pgzlbz.xzit.edu.cn:8070';
const zlbzBackendUrl = 'http://211.65.116.214:8005';
const zlbzFrontendUrl = 'http://211.65.116.214:8085';

const hqglBaseUrl = 'http://hqgl.xzit.edu.cn/SmartTest';
const hqglSystemId = 'AEC93905F80DCC25';

const netAuthBaseUrl = 'http://211.87.126.147:8080/Self';

const requestTimeout = Duration(seconds: 20);

const kUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/146.0.0.0 Safari/537.36';
