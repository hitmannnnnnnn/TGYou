import Foundation
import WebKit

struct StudyTodo: Decodable, Identifiable {
    let id: String
    let title: String
    let course: String
    let remaining: String
    var detail: String
    var usesTaskHandler: Bool? = nil
    var nativeCandidates: [String]? = nil

    // 只使用作业行中实际出现、能与本条作业核对的客户端链接。
    var nativeLink: URL? {
        guard CourseWorkRoute(id) != nil else { return nil }
        for raw in nativeCandidates ?? [] {
            guard let url = URL(string: raw), url.scheme?.lowercased() == "cxstudy",
                  url.user == nil, url.password == nil, url.port == nil, url.fragment == nil,
                  let host = url.host, !host.isEmpty,
                  (host + url.path).range(of: #"(?i)(^|/)(homework|work|task|workdetail|taskdetail|homeworkdetail)(/|$)"#, options: .regularExpression) != nil,
                  let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                  fields.allSatisfy({ ["workid","workrelationid","taskrefid","classid","clazzid","courseid","cpi","answerid","workanswerid","activeid","ut","type"].contains($0.name.lowercased()) }),
                  matches(fields)
            else { continue }
            return url
        }
        return nil
    }

    // 固定文案，不包含页面文本、实际编号、地址或签名。
    var linkSummary: String {
        let route = CourseWorkRoute(id) == nil ? "不完整" : "完整"
        let native = nativeLink != nil ? "匹配" : (nativeCandidates ?? []).isEmpty ? "未发现" : "未通过校验"
        let web = appLink != nil ? "匹配" : detail.isEmpty ? "未发现" : "未通过校验"
        let handler = usesTaskHandler == true ? "有" : "未发现"
        return "作业定位 v3\n课程、班级和作业编号 \(route)\n客户端链接 \(native)\n通用链接 \(web)\n网页点击事件 \(handler)"
    }

    // 仅把平台给出的同一份作业交给 iOS。课程入口和汇总列表不代表作业详情。
    var appLink: URL? {
        guard let url = request?.url, !url.path.lowercased().hasSuffix("/list"),
              !url.path.lowercased().contains("notice"),
              let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        guard !query.contains(where: { ["noticeid", "redirect", "callback"].contains($0.name.lowercased()) }) else { return nil }
        return matches(query) ? url : nil
    }

    private func matches(_ query: [URLQueryItem]) -> Bool {
        let ids = query.filter { ["taskrefid", "workid", "workrelationid"].contains($0.name.lowercased()) }
        guard let work = ids.first?.value, !work.isEmpty,
              ids.allSatisfy({ $0.value == work }) else { return false }
        if let parts = try? JSONDecoder().decode([String].self, from: Data(id.utf8)), parts.count == 3 {
            guard parts[2] == work else { return false }
            for field in query {
                switch field.name.lowercased() {
                case "courseid" where !parts[0].isEmpty && field.value != parts[0]: return false
                case "classid", "clazzid":
                    if !parts[1].isEmpty && field.value != parts[1] { return false }
                default: break
                }
            }
        }
        return true
    }

    var request: URLRequest? {
        guard let url = URL(string: detail), url.scheme == "https", let host = url.host,
              host.hasSuffix(".chaoxing.com"), url.port == nil, url.user == nil, url.password == nil,
              url.query != nil, url.path != CampusWebLists.workList.path,
              url.path.range(of: #"/(work|task|intoexamorwork|active)(/|$)"#, options: [.regularExpression, .caseInsensitive]) != nil
        else { return nil }
        return URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
    }

}

/// 复用学习通网站会话。京东仅在独立的临时 WebKit 容器里读取本次订单页。
@MainActor
enum CampusWebLists {
    nonisolated static let workList = URL(string: "https://mooc1-api.chaoxing.com/mooc-ans/work/stu-work")!

    static func todos() async throws -> ([StudyTodo], HomeworkPage) {
        var request = URLRequest(url: workList)
        request.setValue("https://mobilelearn.chaoxing.com/", forHTTPHeaderField: "Referer")
        let page = HomeworkPage()
        let data = try await read(request, script: homeworkScript, service: "学习通", retained: page.web)
        page.freezeNavigation()
        return (try JSONDecoder().decode([StudyTodo].self, from: data), page)
    }

    struct Parcel: Decodable {
        let id, station, number, pickupCode, summary, status: String
    }

    static func jdParcels(cookies: [ExpressCookie], agent: String) async throws -> [ExpressParcel] {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        for item in cookies where item.isValid && ExpressPlatform.jd.accepts(domain: item.domain) {
            if let cookie = item.cookie { await config.websiteDataStore.httpCookieStore.setCookie(cookie) }
        }
        let request = URLRequest(url: URL(string: "https://order.m.jd.com/center/list.action")!)
        let data = try await read(request, script: jdScript, service: "京东", config: config, agent: agent)
        return try JSONDecoder().decode([Parcel].self, from: data).map {
            ExpressParcel(id: $0.id, station: $0.station, number: $0.number,
                          pickupCode: $0.pickupCode, summary: $0.summary, status: $0.status)
        }
    }

    static func evaluate(_ script: String, on web: WKWebView) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            web.evaluateJavaScript(script, in: nil, in: .defaultClient) { result in
                do {
                    guard let text = try result.get() as? String else {
                        throw ExpressFailure.message("网页没有返回可识别的内容")
                    }
                    continuation.resume(returning: text)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func read(_ request: URLRequest, script: String, service: String,
                             config: WKWebViewConfiguration? = nil,
                             agent: String = "", retained: WKWebView? = nil) async throws -> Data {
        let web = retained ?? WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config ?? WKWebViewConfiguration())
        if !agent.isEmpty { web.customUserAgent = agent }
        var req = request
        req.timeoutInterval = 12
        req.cachePolicy = .reloadIgnoringLocalCacheData
        web.load(req)
        defer { web.stopLoading() }
        let deadline = ContinuousClock.now.advanced(by: .seconds(16))
        var attempts = 0
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(350))
            guard !web.isLoading, let url = web.url else { continue }
            guard url.scheme == "https", url.host == req.url?.host,
                  !url.path.lowercased().contains("login") else {
                throw ExpressFailure.message("请先登录\(service)并完成验证")
            }
            let text = try await evaluate(script, on: web)
            if text == "login" { throw ExpressFailure.message("请登录\(service)或完成网页验证") }
            if text.hasPrefix("[") { return Data(text.utf8) }
            attempts += 1
            if attempts >= 12 { break }
        }
        throw ExpressFailure.message("\(service)列表未能读取，请稍后重试")
    }

    // 作业列表的 goTask 可能依赖学习通客户端。优先保留真实详情链接，否则使用同一行的作业参数。
    static var homeworkScript: String { homeworkPage(target: nil) }

    static func homeworkPage(target: CourseWorkRoute?) -> String {
        // 三个值在 CourseWorkRoute 初始化时均已限定为 ASCII 数字。
        let key = target.map { "JSON.stringify(['\($0.course)','\($0.group)','\($0.work)'])" } ?? "null"
        return #"""
    (() => {
      const body = document.body?.innerText || '';
      const rows = [...document.querySelectorAll('li')].filter(n =>
        /goTask|enc_task|taskrefId/i.test(n.outerHTML));
      if (!rows.length) {
        if (/登录密码|请先登录|验证码登录|安全验证/.test(body)) return 'login';
        return /暂无作业|还没有作业|暂无任务|没有待完成的作业/.test(body) ? '[]' : '';
      }
      const target=\#(key);
      const items = new Map();
      let failed = false;
      for (const row of rows) {
        const text = (row.innerText || row.textContent).replace(/\s+/g,' ').trim();
        const title = row.querySelector('p,h3,h4,.title')?.textContent.trim() || '';
        const meta = text.replace(title,'').replace(/《[^》]*》/g,'');
        if (/已完成|已提交|已批阅|已批复|已通过|已评分|已打分|已交|待批阅|待评分|已截止|已过期|已结束|逾期/.test(meta)) continue;
        const left = meta.match(/(?:剩余\s*)?(?:\d+(?:\.\d+)?\s*(?:天|日|小时|时|分钟|分|秒)\s*)+/)?.[0]?.trim() || '';
        if (!left && row.querySelector('img[src*="-gray."]')) continue;
        if (!left && !/未提交|未交|待提交|未完成|未开始|待完成/.test(meta)) { failed=true; continue; }
        const params = new URLSearchParams();
        let direct = '';
        const usesTaskHandler=/goTask/i.test(row.outerHTML);
        const nativeCandidates=[];
        for (const el of [row,...row.querySelectorAll('[href],[data-appurl],[data-app-url],[data-scheme],[onclick]')]) {
          for (const key of ['href','data-appurl','data-app-url','data-scheme','data','onclick']) {
            const value=el.getAttribute(key)?.trim();
            if (!value) continue;
            // 只读文字中的链接，不执行网页事件。
            const found=value.match(/cxstudy:\/\/[^\s"'<>\\)]+/ig)||[];
            nativeCandidates.push(...found);
            if (/^https:\/\//i.test(value)) {
              try {
                const link=new URL(value);
                if(link.hostname.endsWith('.chaoxing.com')) {
                  for(const [k,v] of link.searchParams) {
                    if (/^(appscheme|appurl)$/i.test(k) && /^cxstudy:\/\//i.test(v)) nativeCandidates.push(v);
                  }
                }
              } catch {}
            }
          }
        }
        for (const raw of [row.getAttribute('data'), ...[...row.querySelectorAll('a[href]')].map(a=>a.getAttribute('href'))]) {
          if (!raw || /^javascript:/i.test(raw)) continue;
          let u; try { u = new URL(raw.includes('?') || !raw.includes('=') ? raw : '?'+raw, document.baseURI); } catch { continue; }
          if(u.protocol !== 'https:' || !(u.hostname.endsWith('.chaoxing.com') || u.origin===new URL(document.baseURI).origin)) continue;
          for(const [k,v] of u.searchParams) if(v && !params.has(k.toLowerCase())) params.set(k.toLowerCase(),v);
          if (u.protocol==='https:' && u.hostname.endsWith('.chaoxing.com') && /\/(task|work|intoexamorwork|active)(\/|$)/i.test(u.pathname) && u.search && !/stu-work$/.test(u.pathname)) direct=u.href;
        }
        const pick=(...keys)=>keys.map(k=>params.get(k)).find(Boolean)||'';
        const workId=pick('taskrefid','workid','workrelationid','activeid');
        const id=workId ? JSON.stringify([pick('courseid'),pick('clazzid','classid'),workId]) : direct;
        if (!id) { failed=true; continue; }
        if(target!==null) {
          if(id!==target) continue;
          const trigger=[row,...row.querySelectorAll('[onclick],a[href]')].find(el=>
            /^(?:return\s+)?goTask\s*\(/.test((el.getAttribute('onclick')||'').trim()) ||
            /^javascript:\s*goTask\s*\(/i.test((el.getAttribute('href')||'').trim()));
          if(!trigger) return 'no-handler';
          trigger.click();
          return 'clicked';
        }
        const detail=direct;
        const course=text.match(/《([^》]+)》/)?.[1] || '';
        let minutes=0;
        for(const m of left.matchAll(/(\d+(?:\.\d+)?)\s*(天|日|小时|时|分钟|分|秒)/g))
          minutes+=Number(m[1]) * (/天|日/.test(m[2])?1440:/时/.test(m[2])?60:m[2]==='秒'?1/60:1);
        const remaining=left ? '剩余 '+left.replace(/^剩余\s*/,'') : (meta.match(/截止(?:时间)?[：: ]*[\d.\/\-月日 :]+/)?.[0] || '未标明截止时间');
        const previous=items.get(id);
        if(previous) {
          previous.detail ||= detail;
          previous.nativeCandidates.push(...nativeCandidates);
        } else items.set(id,{id,detail,usesTaskHandler,nativeCandidates,title:title||text.slice(0,42),course,remaining,minutes:left?minutes:1e9});
      }
      if(target!==null) return 'missing';
      if(failed && !items.size) return '';
      return JSON.stringify([...items.values()].sort((a,b)=>a.minutes-b.minutes));
    })()
    """#
    }

    // 仅从已加载的订单卡片提取物流文字。订单号不当作运单号。
    static let jdScript = #"""
    (() => {
      const body=document.body?.innerText || '';
      if (/请先登录|短信验证码登录|安全验证|账号密码登录/.test(body)) return 'login';
      const rows=[...document.querySelectorAll('[data-orderid],[data-order-id],.order_box,.order_item,.order-item,.orderItem,.order-card,.order_list > li,[class*="orderItem_"],[class*="orderCard_"]')];
      if (!rows.length) {
        // 京东移动页的组件类名可能带随机后缀，按物流状态向上寻找单个商品卡。
        for (const label of document.querySelectorAll('span,div,strong,em')) {
          if (!/^(待取件|待收货|待自提|等待收货|等待自提|运输中|配送中|派送中|已发货|已完成|已取消|已签收)$/.test(label.textContent.trim())) continue;
          let parent=label.parentElement;
          while (parent && parent!==document.body) {
            const statuses=parent.innerText.match(/待取件|待收货|待自提|等待收货|等待自提|运输中|配送中|派送中|已发货|已完成|已取消|已签收/g) || [];
            if (statuses.length>1) break;
            if (parent.querySelector('img') && /查看物流|确认收货|再次购买|取件码|运单号/.test(parent.innerText)) {
              if (!rows.includes(parent)) rows.push(parent);
              break;
            }
            parent=parent.parentElement;
          }
        }
      }
      const items = new Map();
      if (!rows.length) return /暂无订单|没有相关订单|没有找到相关订单/.test(body)?'[]':'';
      let recognized=false, incomplete=false;
      for (const row of rows) {
        const text=(row.innerText||row.textContent).trim();
        if (!text || text.length>3000) continue;
        const status=text.match(/等待自提|待自提|待取件|待收货|等待收货|已到站|配送中|运输中|已发货|派送中|已签收|已完成|已取消|待付款|待发货|交易完成|已送达/)?.[0];
        if (!status) continue;
        recognized=true;
        if (/已完成|已取消|待付款|待发货|交易完成|已签收|已送达/.test(status)) continue;
        const number=text.match(/(?:运单号|物流单号|快递单号|配送单号)[：:\s]*([A-Za-z0-9-]{6,64})/)?.[1]||text.match(/\bJD[A-Z0-9]{8,30}\b/i)?.[0]||'';
        const pickupCode=text.match(/(?:取件码|提货码|自提码)[：:\s]*([A-Za-z0-9-]{3,24})/)?.[1]||'';
        const station=text.match(/(?:自提点|取件地点|提货点)[：:\s]*([^\n]{2,50})/)?.[1]||'';
        const goods=row.querySelector('.goods_name,.goods-name,.product-name,.sku-name,.p-name,[class*="goodsName"],[class*="productName"]');
        const summary=(goods?.textContent.trim()||row.querySelector('img[alt]')?.alt||text.split('\n').map(x=>x.trim()).find(x=>x.length>6 && !/订单|运单|收件|地址|电话|支付|取件码|金额/.test(x))||'').slice(0,110);
        if (!summary && !number && !pickupCode && !station) { incomplete=true; continue; }
        const id=number||row.getAttribute('data-orderid')||row.getAttribute('data-order-id')||[summary,pickupCode,station].join('|');
        if ((summary||number||pickupCode||station) && !items.has(id)) items.set(id,{id,number,summary,station,pickupCode,status});
      }
      return items.size || (recognized && !incomplete) ? JSON.stringify([...items.values()]) : '';
    })()
    """#
}

/// 仅从当前课程页面取作业入口。汇总页的参数不能代替课程列表的授权。
struct CourseWorkRoute {
    let course: String
    let group: String
    let work: String

    init?(_ id: String) {
        guard let parts = try? JSONDecoder().decode([String].self, from: Data(id.utf8)),
              parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.count <= 32 &&
                  $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        course = parts[0]
        group = parts[1]
        work = parts[2]
    }

    var entry: URL {
        URL(string: "https://mooc1.chaoxing.com/visit/stucoursemiddle?courseid=\(course)&clazzid=\(group)&ismooc2=1&v=2")!
    }

    func script(list: Bool) -> String {
        #"""
        (() => {
          const courseId='\#(course)', classId='\#(group)', workId='\#(work)';
          const field=k=>document.getElementById(k)?.value || document.querySelector('input[name="'+k+'"]')?.value || '';
          const page=new URL(location.href).searchParams;
          const cpi=field('cpi') || page.get('cpi');
          const build=(path,args)=>'https://mooc1.chaoxing.com/'+path+'?'+new URLSearchParams(args);
          if (!\#(list ? "true" : "false")) {
            for(const el of document.querySelectorAll('a[href],iframe[src]')) {
              let u; try {u=new URL(el.href||el.src)} catch {continue}
              const q=u.searchParams;
              if(u.origin==='https://mooc1.chaoxing.com' && u.pathname==='/mooc2/work/list' &&
                 q.get('courseId')===courseId && q.get('classId')===classId && q.get('enc')) return u.href;
            }
            const enc=field('workEnc'), stuenc=field('enc'), t=field('t');
            if(!cpi || !enc || !stuenc || !t) return '';
            return build('mooc2/work/list',{courseId,classId,cpi,ut:'s',t,stuenc,enc});
          }
          for(const row of document.querySelectorAll('[data],a[href]')) {
            const raw=row.getAttribute('data')||row.getAttribute('href');
            if(!raw || /^javascript:/i.test(raw)) continue;
            let u; try {u=new URL(raw.includes('?')?raw:'?'+raw,document.baseURI)} catch {continue}
            const q=Object.fromEntries([...u.searchParams].map(([k,v])=>[k.toLowerCase(),v]));
            if((q.taskrefid||q.workid||q.workrelationid)!==workId ||
               (q.courseid||courseId)!==courseId || (q.clazzid||q.classid||classId)!==classId) continue;
            if(u.origin==='https://mooc1.chaoxing.com' && u.pathname==='/mooc-ans/mooc2/work/task' &&
               q.enc && q.workid===workId && q.courseid===courseId && q.classid===classId) return u.href;
            if(q.enc_task && (q.cpi||cpi)) return build('mooc-ans/mooc2/work/task',
              {courseId,classId,cpi:q.cpi||cpi,workId,answerId:q.answerid||q.workanswerid||'',ut:'s',enc:q.enc_task});
          }
          return '';
        })()
        """#
    }
}


/// 仅在待办页保留已登录的列表。用户点选之后才调用对应行的打开事件。
/// 禁止后续页面导航，候选链接须再经 StudyTodo 检查才可交给系统。
@MainActor
final class HomeworkPage: NSObject, WKNavigationDelegate {
    let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    private var watching: StudyTodo?
    private var candidate: URL?
    private var status = ""

    func freezeNavigation() { web.navigationDelegate = self }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        defer { decisionHandler(.cancel) }
        guard candidate == nil, var item = watching, action.sourceFrame.isMainFrame,
              action.request.httpMethod == "GET", let url = action.request.url else { return }
        switch url.scheme?.lowercased() {
        case "cxstudy":
            item.nativeCandidates = [url.absoluteString]
            candidate = item.nativeLink
            status = "事件生成客户端链接，未通过作业校验"
        case "https":
            item.detail = url.absoluteString
            candidate = item.appLink
            status = "事件生成网页地址，未通过作业校验"
        default:
            status = "事件调用其他协议，未转交"
        }
    }

    func resolve(_ item: StudyTodo) async -> (URL?, String) {
        guard let route = CourseWorkRoute(item.id), watching == nil,
              web.url?.scheme == "https", web.url?.host == CampusWebLists.workList.host,
              web.url?.path == CampusWebLists.workList.path else {
            return (nil, "列表定位失效，请下拉刷新")
        }
        watching = item
        status = ""
        candidate = nil
        defer { watching = nil; candidate = nil }
        do {
            let result = try await CampusWebLists.evaluate(CampusWebLists.homeworkPage(target: route), on: web)
            switch result {
            case "clicked": break
            case "no-handler": return (nil, "未找到可单独触发的作业点击事件")
            case "login": return (nil, "列表登录已失效")
            default: return (nil, "当前列表未匹配到作业，请下拉刷新")
            }
            for _ in 0..<25 {
                if let candidate { return (candidate, "点击事件生成匹配链接") }
                try await Task.sleep(for: .milliseconds(100))
            }
            if let candidate { return (candidate, "点击事件生成匹配链接") }
            if !status.isEmpty { return (nil, status) }
            // 只返回类别，不导出函数、请求、链接或用户数据。
            let kind = try? await web.evaluateJavaScript(#"""
            (() => {
              if(typeof window.goTask !== 'function') return 'absent';
              const code=Function.prototype.toString.call(window.goTask);
              if(/jsBridge|messageHandlers|jsBridgeReady|jsBridgePost|jsBridgeRequest|jsCallNative|(?:^|\W)(?:jsBridge|bridge|jsbridge|openInClient)\b/i.test(code)) return 'bridge';
              if(/window\.open|location|\.href/.test(code)) return 'navigation';
              return 'other';
            })()
            """#)
            switch kind as? String {
            case "bridge": return (nil, "检测到客户端内部调用，未生成外部链接")
            case "absent": return (nil, "页面未公开点击函数，未生成外部链接")
            case "navigation": return (nil, "点击函数包含导航逻辑，未观察到外部链接")
            default: return (nil, "已触发点击，2.5 秒内未观察到外部链接")
            }
        } catch {
            return (nil, "列表点击中断，请下拉刷新")
        }
    }
}
