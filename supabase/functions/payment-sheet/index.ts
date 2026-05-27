import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import Stripe from 'https://esm.sh/stripe@12.0.0?target=deno'

const stripe = new Stripe(Deno.env.get('STRIPE_SECRET_KEY') ?? '', {
  httpClient: Stripe.createFetchHttpClient(),
})

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const { amount: rawAmount } = await req.json()
    
    // 🌟 แปลงเป็นตัวเลขให้ชัวร์ และคำนวณเป็นสตางค์
    const amount = Math.round(parseFloat(rawAmount) * 100)

    if (isNaN(amount) || amount <= 0) {
      throw new Error('Invalid amount')
    }

    console.log(`💰 Creating PaymentIntent for: ${amount} THB (cents)`)

    // 3. สร้าง PaymentIntent ใน Stripe
    const paymentIntent = await stripe.paymentIntents.create({
      amount: amount, 
      currency: 'thb',
      automatic_payment_methods: {
        enabled: true, // 🌟 ให้ Stripe ตัดสินใจเลือกวิธีจ่ายเงินตามที่เปิดไว้ใน Dashboard
      },
      metadata: { integration_check: 'accept_a_payment' },
    })


    return new Response(
      JSON.stringify({ 
        clientSecret: paymentIntent.client_secret,
        publishableKey: Deno.env.get('STRIPE_PUBLISHABLE_KEY')
      }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 200,
      }
    )
  } catch (error) {
    console.error(`❌ Stripe Error: ${error.message}`)
    return new Response(
      JSON.stringify({ error: error.message }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 400,
      }
    )
  }
})
