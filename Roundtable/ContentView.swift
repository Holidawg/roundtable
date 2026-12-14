import SwiftUI
import Playgrounds
let beige = Color(red: 253.0/255,green: 249.0/255, blue:224.0/255)
let gray = Color(red: 37/255, green: 37/255, blue: 37/255)
struct ContentView: View {
    var body: some View {
        VStack(alignment: .center){
            Image("Meeting")
                .resizable()
                .scaledToFit()
                .cornerRadius(16)
                .frame(width:200, height: 300)
                
                
            HStack{
                Text("Roundtable")
                    .font(.title)
                    .bold()
                
                Image(systemName: "ear.badge.waveform")
                    .font(.title)
                
                }
            
            Text("Group conversations made easy.")
                .multilineTextAlignment(.leading)
                
                
            
        }
        .padding(24)
        .foregroundStyle(gray)
        .background(){
            RoundedRectangle(cornerRadius: 16)
                .fill(beige)
                .shadow(radius: 15)
                
        }
    }
}

#Preview{
    ContentView()
}

