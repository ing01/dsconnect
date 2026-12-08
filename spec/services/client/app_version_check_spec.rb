require 'rails_helper'

RSpec.describe Client::AppVersionCheck do
  def configure(latest: nil, min: nil, android_url: nil, ios_url: nil)
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('MOBILE_APP_LATEST_VERSION', '').and_return(latest.to_s)
    allow(GlobalConfigService).to receive(:load).with('MOBILE_APP_MIN_VERSION', '').and_return(min.to_s)
    allow(GlobalConfigService).to receive(:load).with('MOBILE_APP_IOS_STORE_URL', '').and_return(ios_url.to_s)
    allow(GlobalConfigService).to receive(:load)
      .with('MOBILE_APP_ANDROID_STORE_URL', described_class::DEFAULT_ANDROID_URL)
      .and_return(android_url || described_class::DEFAULT_ANDROID_URL)
  end

  def check(version, platform: 'android')
    described_class.new(platform: platform, version: version).perform
  end

  it 'says nothing when no version is configured' do
    configure

    expect(check('1.0.100')).to include(update_available: false, update_required: false)
  end

  it 'offers the update when a newer version exists, without forcing it' do
    configure(latest: '1.0.140', min: '1.0.100')

    result = check('1.0.136')

    expect(result).to include(update_available: true, update_required: false, latest_version: '1.0.140')
  end

  it 'forces the update below the minimum version' do
    configure(latest: '1.0.140', min: '1.0.137')

    expect(check('1.0.136')).to include(update_available: true, update_required: true)
  end

  it 'compares numbers, not text (1.0.9 is older than 1.0.10)' do
    configure(latest: '1.0.10')

    expect(check('1.0.9')[:update_available]).to be(true)
    expect(check('1.0.10')[:update_available]).to be(false)
  end

  it 'ignores the build number after the plus sign' do
    configure(latest: '1.0.140')

    expect(check('1.0.140+141')[:update_available]).to be(false)
  end

  it 'never warns when the app does not say its version or it is unreadable' do
    configure(latest: '1.0.140', min: '1.0.139')

    expect(check(nil)).to include(update_available: false, update_required: false)
    expect(check('banana')).to include(update_available: false, update_required: false)
  end

  it 'points Android to the Play Store by default and iOS to its own link' do
    configure(latest: '1.0.140', ios_url: 'https://apps.apple.com/app/id1')

    expect(check('1.0.1')[:store_url]).to eq(described_class::DEFAULT_ANDROID_URL)
    expect(check('1.0.1', platform: 'ios')[:store_url]).to eq('https://apps.apple.com/app/id1')
  end

  it 'has no store button on iOS when no link is configured' do
    configure(latest: '1.0.140')

    expect(check('1.0.1', platform: 'ios')[:store_url]).to be_nil
  end
end
