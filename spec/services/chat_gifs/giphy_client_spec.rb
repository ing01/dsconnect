require 'rails_helper'

RSpec.describe ChatGifs::GiphyClient do
  let(:payload) do
    {
      'data' => [
        { 'id' => 'a', 'title' => 'gato', 'images' => {
          'fixed_height' => { 'url' => 'https://media1.giphy.com/media/a/200.gif?cid=x', 'width' => '300', 'height' => '200' },
          'fixed_height_small' => { 'url' => 'https://media1.giphy.com/media/a/100.gif?cid=x' }
        } },
        { 'id' => 'b', 'title' => 'fora', 'images' => { 'fixed_height' => { 'url' => 'https://evil.example/b.gif' } } }
      ],
      'pagination' => { 'total_count' => 100, 'count' => 24, 'offset' => 0 }
    }
  end

  before do
    allow(described_class).to receive(:api_key).and_return('key')
    response = instance_double(Net::HTTPOK, body: payload.to_json)
    allow(response).to receive(:is_a?).with(Net::HTTPSuccess).and_return(true)
    allow(Net::HTTP).to receive(:start).and_return(response)
  end

  it 'keeps only Giphy media URLs, without tracking params, and paginates' do
    result = described_class.new.search(query: 'gato')
    expect(result[:items].map { |i| i[:id] }).to eq(['a'])
    expect(result[:items].first[:url]).to eq('https://media1.giphy.com/media/a/200.gif')
    expect(result[:next_offset]).to eq(24)
  end

  it 'recognizes media URLs' do
    expect(described_class.media_url?('https://media3.giphy.com/media/x/g.gif')).to be true
    expect(described_class.media_url?('https://giphy.com.evil.io/x.gif')).to be false
  end
end
