require 'rails_helper'

RSpec.describe 'Fotos com endereço fixo', type: :request do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, :with_avatar, account: account) }
  let(:address) { URI(contact.avatar_url).request_uri }

  it 'dá sempre o mesmo endereço, que o navegador guarda' do
    expect(contact.avatar_url).to eq(Contact.find(contact.id).avatar_url)
    expect(address).to start_with('/outsider/fotos/').and end_with('/perfil/avatar.png')

    get address
    expect(response).to have_http_status(:success)
    expect(response.media_type).to eq('image/png')
    expect(response.headers['Cache-Control']).to include('private', 'immutable', "max-age=#{1.year.to_i}")
    expect(response.headers['Set-Cookie']).to be_blank
  end

  it 'aproveita a redução que o Chatwoot já fez' do
    contact.avatar.representation(resize_to_fill: [250, nil]).processed
    expect { get address }.not_to change(ActiveStorage::VariantRecord, :count)
    expect(response).to have_http_status(:success)
  end

  it 'só abre endereço assinado pelo servidor' do
    get address.sub('--', '--0')
    expect(response).to have_http_status(:not_found)
    expect(response.headers['Cache-Control']).to include('no-store')

    get address.sub('/perfil/', '/enorme/')
    expect(response).to have_http_status(:not_found)
  end

  it 'não entrega arquivo que não é foto' do
    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new('<script>1</script>'), filename: 'a.html', content_type: 'text/html')
    get "/outsider/fotos/#{blob.signed_id}/original/a.html"
    expect(response).to have_http_status(:not_found)
  end

  it 'usa o mesmo endereço na miniatura das imagens das conversas' do
    message = create(:message, account: account)
    attachment = message.attachments.new(account_id: account.id, file_type: :image)
    attachment.file.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'foto da peça.png', content_type: 'image/png')
    attachment.save!

    get URI(attachment.push_event_data[:thumb_url]).request_uri
    expect(response).to have_http_status(:success)
    expect(attachment.push_event_data[:data_url]).to include('/rails/active_storage/blobs/redirect/')
  end
end
