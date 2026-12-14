require 'openssl'
require 'base64'
require 'net/http'
require 'json'
def encode(data)
  Base64.urlsafe_encode64(data, padding: false)
end
def api(path)
  now = Time.now.to_i
  jwt = [encode({alg:'ES256',kid:ENV.fetch('KID'),typ:'JWT'}.to_json),encode({iss:ENV.fetch('ISS'),iat:now-10,exp:now+600,aud:'appstoreconnect-v1'}.to_json)].join('.')
  key = OpenSSL::PKey.read(File.read(ENV.fetch('AUTH')))
  sig = OpenSSL::ASN1.decode(key.sign('SHA256',jwt)).value.map{|n| n.value.to_s(2).rjust(32,"\0")}.join
  uri = URI("https://api.appstoreconnect.apple.com/v1/#{path}")
  res = Net::HTTP.get_response(uri,{'Authorization'=>"Bearer #{jwt}.#{encode(sig)}"})
  abort "API #{path.split('?').first} HTTP #{res.code}" unless res.is_a?(Net::HTTPSuccess)
  JSON.parse(res.body).fetch('data')
end
$stdout.sync=true
bundle='com.hitman.tgyou'
app=api("apps?filter[bundleId]=#{bundle}").first or abort '未找到应用'
puts "App ID #{app.fetch('id')}"
%W[#{bundle} #{bundle}.widget].each do |id|
  item=api("bundleIds?filter[identifier]=#{id}").first
  puts "#{id} 注册=#{!!item}"
  if item
    puts api("bundleIds/#{item['id']}/bundleIdCapabilities").map{|x|x['attributes']['capabilityType']}.join(',')
  end
end
puts "分发证书数量 #{api('certificates?filter[certificateType]=DISTRIBUTION').size}"
puts "内部组数量 #{api("betaGroups?filter[app]=#{app['id']}&filter[isInternalGroup]=true").size}"

if ENV['POLL']
  80.times do
    build=api("builds?filter[app]=#{app['id']}&filter[version]=#{ENV.fetch('BUILD')}").first
    if build
      state=build['attributes']['processingState']
      puts "处理状态 #{state}"
      abort '苹果处理失败' if %w[FAILED INVALID].include?(state)
      if state=='VALID'
        detail=api("builds/#{build['id']}/buildBetaDetail")['attributes']
        puts "状态 #{detail['internalBuildState']} 构建 #{build['id']}"
        exit 0 if %w[READY_FOR_BETA_TESTING IN_BETA_TESTING].include?(detail['internalBuildState'])
        abort '需要处理加密声明' if detail['internalBuildState']=='MISSING_EXPORT_COMPLIANCE'
      end
    else
      puts '处理队列等待中'
    end
    sleep 30
  end
  abort '等待超时，请核对苹果后台'
end
