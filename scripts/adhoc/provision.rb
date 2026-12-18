# 只管理这一台设备的 Ad Hoc 描述文件，不修改其他分发方式的签名资源。
require 'openssl'
require 'net/http'
require 'base64'
require 'json'
require 'yaml'
require 'fileutils'
require 'time'
$stdout.sync = true

def encode(bytes)
  Base64.urlsafe_encode64(bytes, padding: false)
end

def api(path, data = nil)
  now = Time.now.to_i
  token = [encode({alg:'ES256',kid:ENV.fetch('KID'),typ:'JWT'}.to_json),
           encode({iss:ENV.fetch('ISS'),iat:now-10,exp:now+600,aud:'appstoreconnect-v1'}.to_json)].join('.')
  signature = OpenSSL::ASN1.decode(@auth.sign('SHA256',token)).value.map{|n|n.value.to_s(2).rjust(32,"\0")}.join
  uri = URI("https://api.appstoreconnect.apple.com/v1/#{path}")
  req = data ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
  req['Authorization'] = "Bearer #{token}.#{encode(signature)}"
  if data
    req['Content-Type'] = 'application/json'
    req.body = {data:data}.to_json
  end
  res = Net::HTTP.start(uri.host,uri.port,use_ssl:true){|http|http.request(req)}
  unless res.is_a?(Net::HTTPSuccess)
    codes = (JSON.parse(res.body)['errors'].map{|e|e['code']}.join(',') rescue '')
    abort "苹果接口失败 #{path.split(/[?\/]/).first} HTTP #{res.code} #{codes}"
  end
  JSON.parse(res.body).fetch('data')
end

def normalized(udid)
  udid.delete('-').upcase
end

begin
  pem = ENV.fetch('KEY').gsub('\n',"\n")
  @auth = OpenSSL::PKey.read(pem.include?('BEGIN PRIVATE KEY') ? pem : Base64.decode64(pem))
  key = OpenSSL::PKey::RSA.new(ENV.fetch('SIGN_RSA'))
  team = ENV.fetch('TEAM')
  udid = ENV.fetch('UDID').strip
  abort '设备格式不正确' unless udid =~ /\A(?:[0-9a-f]{8}-[0-9a-f]{16}|[0-9a-f]{40})\z/i
  spec = File.read('project.yml')
  targets = {}
  YAML.safe_load(spec).fetch('targets').each do |name,t|
    type = t.fetch('type')
    next if %w[bundle.unit-test bundle.ui-testing library.static].include?(type)
    abort "需单独核对新目标类型 #{type}" unless type == 'application' || type.include?('extension') || type == 'app-clip'
    cfg = t.fetch('settings').fetch('base')
    id = cfg.fetch('PRODUCT_BUNDLE_IDENTIFIER')
    abort '目标标识无效或重复' if targets.key?(id) || id !~ /\A[A-Za-z0-9.-]+\z/
    item = api("bundleIds?filter[identifier]=#{id}").find{|b|b['attributes']['identifier']==id}
    abort "应用标识未注册 #{id}" unless item
    targets[id] = {bid:item['id'], ent:cfg['CODE_SIGN_ENTITLEMENTS'], version:cfg.fetch('MARKETING_VERSION')}
    puts "分发目标 #{name} #{id}"
  end
  abort '缺少主程序或小组件' unless %w[com.hitman.tgyou com.hitman.tgyou.widget].all?{|id|targets.key?(id)}
  match = api('certificates?filter[certificateType]=DISTRIBUTION').find do |c|
    x = OpenSSL::X509::Certificate.new(Base64.decode64(c['attributes'].fetch('certificateContent')))
    x.public_key.n==key.n && x.not_before<=Time.now && x.not_after>Time.now && x.subject.to_a.any?{|k,v,*_|k=='OU' && v==team}
  end
  if !match && ENV['RENEW_MISSING']=='true'
    csr = OpenSSL::X509::Request.new
    csr.version = 0
    csr.subject = OpenSSL::X509::Name.parse('/CN=TGYou Ad Hoc')
    csr.public_key = key.public_key
    csr.sign(key, OpenSSL::Digest::SHA256.new)
    match = api('certificates',{type:'certificates',attributes:{certificateType:'DISTRIBUTION',csrContent:csr.to_pem}})
    puts '已申请新分发证书'
  end
  abort '没有可复用的有效分发证书，未新建或吊销证书' unless match
  cert = OpenSSL::X509::Certificate.new(Base64.decode64(match['attributes']['certificateContent']))
  abort '分发证书与密钥或团队不符' unless cert.public_key.n==key.n && cert.subject.to_a.any?{|k,v,*_|k=='OU' && v==team}
  puts "分发证书到期 #{cert.not_after.utc.iso8601}"
  devices = api('devices?filter[platform]=IOS&limit=200')
  device = devices.find{|d|normalized(d['attributes']['udid'])==normalized(udid)}
  if !device
    abort '设备列表过长，禁止盲目注册' if devices.length>=200
    device = api('devices',{type:'devices',attributes:{name:'TGYou Test iPhone',platform:'IOS',udid:udid}})
    puts '已向苹果注册设备'
  end
  attrs = device.fetch('attributes')
  abort '设备标识、类型或启用状态不符' unless normalized(attrs['udid'])==normalized(udid) && attrs['deviceClass']=='IPHONE' && attrs['status']=='ENABLED'
  puts '目标 iPhone 已注册并启用'
  dir = File.expand_path('~/Library/Developer/Xcode/UserData/Provisioning Profiles')
  FileUtils.mkdir_p(dir)
  targets.each do |id,t|
    suffix = OpenSSL::Digest::SHA256.hexdigest([device['id'],match['id'],t[:ent] && File.read(t[:ent])].join('|'))[0,14]
    name = "TGYou-AdHoc-#{id}-#{suffix}"
    profile = api("profiles?filter[name]=#{name}").find do |p|
      a = p['attributes']
      a['name']==name && a['profileType']=='IOS_APP_ADHOC' && a['profileState']=='ACTIVE' && Time.parse(a['expirationDate'])>Time.now
    end
    unless profile
      profile = api('profiles',{type:'profiles',attributes:{name:name,profileType:'IOS_APP_ADHOC'},
        relationships:{bundleId:{data:{type:'bundleIds',id:t[:bid]}},
          certificates:{data:[{type:'certificates',id:match['id']}]},
          devices:{data:[{type:'devices',id:device['id']}]}}})
    end
    a = profile['attributes']
    abort '描述文件状态异常' unless a['profileType']=='IOS_APP_ADHOC' && a['profileState']=='ACTIVE'
    t[:profile] = name
    t[:path] = "#{dir}/#{a.fetch('uuid')}.mobileprovision"
    File.binwrite(t[:path], Base64.decode64(a.fetch('profileContent')))
    line = "PRODUCT_BUNDLE_IDENTIFIER: #{id}\n"
    abort '不支持的工程设置' unless spec.scan(line).length==1
    spec.sub!(line, line+"        CODE_SIGN_STYLE: Manual\n        CODE_SIGN_IDENTITY: Apple Distribution\n        DEVELOPMENT_TEAM: #{team}\n        PROVISIONING_PROFILE_SPECIFIER: #{name}\n")
    puts "已匹配 Ad Hoc 描述文件 #{id}"
  end
  File.write('project.yml',spec)
  File.write('build/targets.json',JSON.generate(targets))
  File.binwrite('build/distribution.der',cert.to_der)
  ssl = %w[/opt/homebrew /usr/local].map { |root| "#{root}/opt/openssl@3/bin/openssl" }.find { |path| File.executable?(path) }
  abort '找不到 Homebrew OpenSSL 3' unless ssl
  IO.popen([ssl,'pkcs12','-export','-legacy','-keypbe','PBE-SHA1-3DES','-certpbe','PBE-SHA1-3DES','-macalg','sha1','-passout','env:PASS','-out',ENV.fetch('P12')],'w') do |io|
    io.write(key.to_pem+cert.to_pem)
  end
  abort '签名容器生成失败' unless $?.success?
rescue StandardError => e
  abort "签名准备失败 #{e.class} 行 #{e.backtrace_locations.find{|f| f.path==__FILE__}.to_s.split(':')[1]}"
end
